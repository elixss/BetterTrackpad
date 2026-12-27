import AppKit

/// Ein Preset als lesbare JSON-Datei: zum Teilen und damit Agenten es bearbeiten können.
///
/// Bewusst getrennt von `GridPreset`, damit sich die interne Speicherung ändern darf.
/// Fehlermeldungen sind englisch, denn vor allem Agenten lesen sie.
struct PresetDocument: Codable, Equatable {
    static let format = "better-trackpad-preset"
    static let version = 1

    struct Action: Codable, Equatable {
        var kind: String
        var value: String?
        var title: String?
    }

    struct Field: Codable, Equatable {
        var column: Int
        var row: Int
        var width: Int?
        var height: Int?
        var function: String?
        /// Nur Regler: `horizontal` oder `vertical`.
        var direction: String?
        var action: Action?
        var firstClick: Action?
        var secondClick: Action?
        var holdSeconds: Double?
        var minimumGrams: Double?
        var firstClickGrams: Double?
        var secondClickGrams: Double?
        var instant: Bool?
        /// Nur Regler und Timer: `rest`, `firstClick` oder `secondClick`.
        var startsWith: String?
    }

    var format: String?
    var version: Int?
    var id: String?
    var name: String
    var columns: Int
    var rows: Int
    var fields: [Field]

    struct Problem: LocalizedError {
        var text: String
        var errorDescription: String? { text }
        init(_ text: String) { self.text = text }
    }
}

// MARK: - Lesen und Schreiben

extension PresetDocument {
    /// Mehr hat kein Raster nötig; schützt vor versehentlich gewählten Riesendateien.
    static let maximumSize = 1_000_000

    init(data: Data) throws {
        guard data.count <= Self.maximumSize else { throw Problem("The file is too large.") }
        do {
            self = try JSONDecoder().decode(PresetDocument.self, from: data)
        } catch let error as DecodingError {
            throw Problem(Self.explain(error))
        }
        if let format, format != Self.format { throw Problem("“format” must be “\(Self.format)”.") }
        if let version, version > Self.version {
            throw Problem("This preset was made with a newer version of Better Trackpad.")
        }
    }

    var data: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? encoder.encode(self)) ?? Data()
    }

    private static func explain(_ error: DecodingError) -> String {
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
        }
        switch error {
        case .keyNotFound(let key, let context):
            let place = path(context)
            return "“\(key.stringValue)” is missing\(place.isEmpty ? "" : " in \(place)")."
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "“\(path(context))” has the wrong type."
        case .dataCorrupted(let context):
            let place = path(context)
            return place.isEmpty ? "This is not valid JSON." : "“\(place)” is not valid."
        @unknown default:
            return "This is not a valid preset."
        }
    }
}

// MARK: - Aus einem Preset

extension PresetDocument {
    @MainActor
    init(_ preset: GridPreset, layout: GridLayout, includesID: Bool = true) {
        self.init(
            format: Self.format, version: Self.version, id: includesID ? preset.id : nil, name: preset.name,
            columns: layout.columns, rows: layout.rows, fields: layout.fields.map(Field.init))
    }

    /// Zum Weitergeben: Verweise auf andere eigene Presets gäbe es beim Empfänger nicht.
    func withoutReferences() -> PresetDocument {
        var copy = self
        func clean(_ action: inout Action?) {
            guard action?.kind == MacroKind.switchPreset.rawValue, let value = action?.value,
                  value != MacroAction.nextPreset, !GridPreset.builtIn.contains(where: { $0.id == value })
            else { return }
            action?.value = nil
            action?.title = nil
        }
        for index in copy.fields.indices {
            clean(&copy.fields[index].action)
            clean(&copy.fields[index].firstClick)
            clean(&copy.fields[index].secondClick)
        }
        return copy
    }
}

private extension PresetDocument.Field {
    static let stages = ["rest", "firstClick", "secondClick"]

    @MainActor
    init(_ field: GridField) {
        let isAction = field.function == .action
        func level(_ index: Int) -> PressureLevel? {
            isAction && field.levels.indices.contains(index) ? field.levels[index] : nil
        }
        func action(_ action: MacroAction) -> PresetDocument.Action? {
            action.kind == .nothing ? nil : .init(action)
        }
        self.init(
            column: field.area.column, row: field.area.row, width: field.area.columns, height: field.area.rows,
            function: field.function.rawValue,
            direction: field.function.slider == nil ? nil : field.isHorizontal ? "horizontal" : "vertical",
            action: isAction ? action(field.action) : nil,
            firstClick: level(0).flatMap { action($0.action) }, secondClick: level(1).flatMap { action($0.action) },
            holdSeconds: isAction ? field.holdDuration : nil, minimumGrams: field.minimumPressure,
            firstClickGrams: level(0)?.pressure, secondClickGrams: level(1)?.pressure,
            instant: field.isInstant ? true : nil,
            startsWith: isAction || field.stage == 0 ? nil : Self.stages[field.stage])
    }
}

extension PresetDocument.Action {
    @MainActor
    init(_ action: MacroAction) {
        let value = action.kind == .keyShortcut ? action.shortcut.map(KeyText.text) : action.parameter
        self.init(
            kind: action.kind.rawValue, value: value?.isEmpty == false ? value : nil,
            title: action.customTitle.isEmpty ? nil : action.customTitle)
    }
}

// MARK: - Zu einem Preset

extension PresetDocument {
    /// `strict` verlangt, dass genannte Apps auch da sind. Beim Import von anderen Macs fehlt
    /// oft eine, das zeigt die App dann beim Auslösen.
    @MainActor
    func layout(presets: [GridPreset], strict: Bool) throws -> GridLayout {
        guard !trimmedName.isEmpty, trimmedName.count <= 60 else {
            throw Problem("“name” must have 1 to 60 characters.")
        }
        guard (1...10).contains(columns) else { throw Problem("“columns” must be between 1 and 10.") }
        guard (1...8).contains(rows) else { throw Problem("“rows” must be between 1 and 8.") }
        var layout = GridLayout(columns: columns, rows: rows)
        for (index, field) in fields.enumerated() {
            do {
                let new = try field.gridField(presets: presets, strict: strict)
                guard new.area.column >= 0, new.area.row >= 0, new.area.columns > 0, new.area.rows > 0,
                      new.area.columns <= columns, new.area.rows <= rows,
                      new.area.column <= columns - new.area.columns, new.area.row <= rows - new.area.rows
                else { throw Problem("does not fit into the grid of \(columns) × \(rows) cells.") }
                if let other = layout.fields.firstIndex(where: { $0.area.intersects(new.area) }) {
                    throw Problem("overlaps field \(other).")
                }
                layout.fields.append(new)
            } catch {
                throw Problem("Field \(index) (counting from 0): \(error.localizedDescription)")
            }
        }
        return layout
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}

private extension PresetDocument.Field {
    typealias Problem = PresetDocument.Problem

    @MainActor
    func gridField(presets: [GridPreset], strict: Bool) throws -> GridField {
        guard let function = GridField.Function(rawValue: function ?? "action") else {
            let all = GridField.Function.allCases.map(\.rawValue).joined(separator: ", ")
            throw Problem("“function” must be one of: \(all).")
        }
        // Vor dem Rechnen prüfen, sonst liefe eine Summe riesiger Zahlen über.
        guard [column, row, width ?? 1, height ?? 1].allSatisfy({ (0...10).contains($0) }) else {
            throw Problem("does not fit into the grid.")
        }
        var field = GridField(
            area: GridArea(column: column, row: row, columns: width ?? 1, rows: height ?? 1), function: function)
        if let minimumGrams {
            guard AppSettings.pressures.contains(minimumGrams) else {
                throw Problem("“minimumGrams” must be between 0 and 100.")
            }
            field.minimumPressure = minimumGrams
        }
        field.isInstant = instant ?? false
        if let startsWith {
            guard function != .action else {
                throw Problem("“startsWith” is only for volume, brightness, media and timer. Use “firstClick” or “secondClick” instead.")
            }
            guard let stage = Self.stages.firstIndex(of: startsWith) else {
                throw Problem("“startsWith” must be one of: \(Self.stages.joined(separator: ", ")).")
            }
            field.stage = stage
        }
        guard function == .action else {
            guard action == nil, firstClick == nil, secondClick == nil else {
                throw Problem("only fields with the function “action” can have actions.")
            }
            switch direction {
            case nil: field.isHorizontal = field.area.columns > field.area.rows
            case "horizontal": field.isHorizontal = true
            case "vertical": field.isHorizontal = false
            default: throw Problem("“direction” must be “horizontal” or “vertical”.")
            }
            return field
        }
        guard action != nil || firstClick != nil || secondClick != nil else {
            throw Problem("needs an “action”, a “firstClick” or a “secondClick”.")
        }
        field.action = try action?.macro(presets: presets, strict: strict) ?? MacroAction(kind: .nothing)
        guard !field.opensChooser || firstClick == nil && secondClick == nil else {
            throw Problem("a field that opens the preset list can't have click actions.")
        }
        for (stage, extra) in [(1, firstClick), (2, secondClick)] {
            guard let extra else { continue }
            field.setAction(try extra.macro(presets: presets, strict: strict), at: stage, grams: 0)
        }
        for (index, grams) in [firstClickGrams, secondClickGrams].enumerated() {
            guard let grams, field.levels.indices.contains(index) else { continue }
            guard (0...GridField.maximumLevelPressure).contains(grams) else {
                throw Problem("click pressures must be between 0 and 200 grams.")
            }
            field.levels[index].pressure = grams
        }
        if let holdSeconds {
            guard holdSeconds == 0 || GridField.holdDurations.contains(holdSeconds) else {
                throw Problem("“holdSeconds” must be 0 (off) or between 0.5 and 5.")
            }
            field.holdDuration = holdSeconds
        }
        return field
    }
}

extension PresetDocument.Action {
    typealias Problem = PresetDocument.Problem

    @MainActor
    func macro(presets: [GridPreset], strict: Bool) throws -> MacroAction {
        guard let kind = MacroKind(rawValue: kind), kind != .nothing else {
            throw Problem("unknown action kind “\(kind)”.")
        }
        let value = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var action = MacroAction(kind: kind, customTitle: title ?? "")
        switch kind {
        case .openApp:
            guard !value.isEmpty else { throw Problem("“openApp” needs an app as “value”.") }
            if let path = InstalledApps.path(for: value) {
                action.parameter = path
            } else if strict || !value.hasSuffix(".app") {
                throw Problem("the app “\(value)” is not installed.")
            } else {
                action.parameter = value
            }
        case .openURL, .runShortcut, .runCommand:
            guard !value.isEmpty else { throw Problem("“\(kind.rawValue)” needs a “value”.") }
            action.parameter = value
        case .keyShortcut:
            action.shortcut = try KeyText.shortcut(value)
        case .switchPreset:
            action.parameter = value
            if let own = presets.first(where: { $0.id == value && !$0.isBuiltIn }) {
                action.customTitle = own.name
            } else if strict, !value.isEmpty, value != MacroAction.nextPreset,
                      !presets.contains(where: { $0.id == value }) {
                throw Problem("there is no preset with the ID “\(value)”.")
            }
        case .muteMicrophone:
            action.parameter = value
            if action.customTitle.isEmpty {
                action.customTitle = Microphone.available.first { $0.id == value }?.name ?? ""
            }
        default:
            guard value.isEmpty else { throw Problem("“\(kind.rawValue)” takes no “value”.") }
        }
        return action
    }
}
