import Foundation

/// Ein Raster mit Namen: mitgeliefert oder selbst gespeichert.
struct GridPreset: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name: String
    var layout: GridLayout

    var isBuiltIn: Bool { Self.builtIn.contains { $0.id == id } }

    /// Einmal je Start erzeugt, damit die IDs der Felder gleich bleiben. Die Namen dürfen
    /// übersetzt sein, denn ein Sprachwechsel startet die App neu.
    static let builtIn = [
        // Alles liegt am Rand, die Mitte bleibt bis auf den Timer frei.
        GridPreset(id: "edges", name: String(localized: "Edges"), layout: GridLayout(columns: 10, rows: 6, fields: [
            slider(.brightness, 0, 0, height: 6),
            slider(.volume, 9, 0, height: 6),
            slider(.media, 1, 5, width: 6),
            action(MacroAction.defaults[0], 1, 0, width: 2),
            action(MacroAction.defaults[1], 3, 0, width: 2),
            action(MacroAction.defaults[2], 5, 0, width: 2),
            action(MacroAction.defaults[3], 7, 0, width: 2),
            action(.switchPreset, 7, 5, width: 2),
            GridField(area: GridArea(column: 4, row: 2, columns: 2, rows: 2), function: .timer),
        ])),
        GridPreset(id: "corners", name: String(localized: "Corners"), layout: GridLayout(columns: 4, rows: 3, fields: [
            action(MacroAction.defaults[0], 0, 0),
            action(MacroAction.defaults[1], 3, 0),
            action(MacroAction.defaults[2], 0, 2),
            action(MacroAction.defaults[3], 3, 2),
            action(.switchPreset, 1, 0, width: 2),
        ])),
        GridPreset(id: "media", name: String(localized: "Media"), layout: GridLayout(columns: 6, rows: 4, fields: [
            action(.playPause, 1, 1, width: 3, height: 2),
            action(.previousTrack, 0, 1, height: 2),
            action(.nextTrack, 4, 1, height: 2),
            action(.mute, 0, 0),
            action(.muteMicrophone, 1, 0, width: 2),
            action(.switchPreset, 3, 0, width: 2),
            slider(.volume, 5, 0, height: 4),
            slider(.media, 0, 3, width: 5),
        ])),
        // Jede Aktion liegt dort, wohin sie das Fenster schiebt.
        GridPreset(id: "windows", name: String(localized: "Windows"), layout: GridLayout(columns: 6, rows: 4, fields: [
            action(.windowLeft, 0, 0, height: 4),
            action(.windowRight, 5, 0, height: 4),
            action(.windowFill, 1, 0, width: 4),
            action(.windowCenter, 2, 1, width: 2, height: 2),
            action(.previousSpace, 1, 1, height: 2),
            action(.nextSpace, 4, 1, height: 2),
            action(.missionControl, 1, 3, width: 2),
            action(.switchPreset, 3, 3, width: 2),
        ])),
        GridPreset(id: "browser", name: String(localized: "Browser"), layout: GridLayout(columns: 6, rows: 4, fields: [
            action(.newTab, 0, 0, width: 2),
            action(.reload, 2, 0, width: 2),
            action(.closeWindow, 4, 0, width: 2),
            action(.previousTab, 0, 1, height: 2),
            action(.nextTab, 5, 1, height: 2),
            action(.reopenTab, 0, 3, width: 2),
            action(.find, 2, 3, width: 2),
            action(.switchPreset, 4, 3, width: 2),
        ])),
        GridPreset(id: "writing", name: String(localized: "Writing"), layout: GridLayout(columns: 4, rows: 3, fields: [
            action(.undo, 0, 0), action(.redo, 1, 0), action(.find, 2, 0), action(.switchPreset, 3, 0),
            action(.copy, 0, 1), action(.paste, 3, 1),
            action(.bold, 0, 2), action(.italic, 1, 2), action(.underline, 2, 2), action(.emoji, 3, 2),
        ])),
        // Mikrofon und Lautsprecher liegen weit auseinander, damit man sie nicht verwechselt.
        GridPreset(id: "builtin.meetings", name: String(localized: "Meetings"), layout: GridLayout(columns: 6, rows: 4, fields: [
            action(.muteMicrophone, 0, 0, width: 2),
            action(.quickNote, 2, 0, width: 2),
            action(.switchPreset, 4, 0, width: 2),
            action(.fullScreen, 0, 1, height: 2),
            slider(.volume, 5, 1, height: 2),
            action(.keepAwake, 0, 3, width: 2),
            action(.mute, 4, 3, width: 2),
        ])),
        // Vom Timer unten links ist Platz für Stunden nach oben und Minuten nach rechts.
        GridPreset(id: "builtin.focus", name: String(localized: "Focus Time"), layout: GridLayout(columns: 6, rows: 5, fields: [
            action(.darkMode, 0, 0, width: 2),
            action(.keepAwake, 2, 0, width: 2),
            action(.switchPreset, 4, 0, width: 2),
            slider(.brightness, 0, 1, height: 3),
            slider(.volume, 5, 1, height: 3),
            GridField(area: GridArea(column: 0, row: 4, columns: 2), function: .timer),
            action(.playPause, 4, 4, width: 2),
        ])),
        GridPreset(id: "builtin.research", name: String(localized: "Research"), layout: GridLayout(columns: 6, rows: 4, fields: [
            action(.copy, 0, 0, width: 2),
            action(.pastePlain, 2, 0, width: 2),
            action(.switchPreset, 4, 0, width: 2),
            action(.previousTab, 0, 1, height: 2),
            action(.nextTab, 5, 1, height: 2),
            action(.windowLeft, 0, 3),
            action(.find, 1, 3, width: 2),
            action(.quickNote, 3, 3, width: 2),
            action(.windowRight, 5, 3),
        ])),
        GridPreset(id: "builtin.screenshots", name: String(localized: "Screenshots"), layout: GridLayout(columns: 6, rows: 4, fields: [
            action(.screenshotArea, 0, 0, width: 2),
            action(.screenshotCopy, 2, 0, width: 2),
            action(.switchPreset, 4, 0, width: 2),
            action(.screenshotFull, 0, 1, height: 2),
            action(.paste, 5, 1, height: 2),
            action(.screenshotTools, 0, 3, width: 2),
            action(.showDesktop, 2, 3, width: 2),
            action(.quickNote, 4, 3, width: 2),
        ])),
        GridPreset(id: "builtin.quick-access", name: String(localized: "Quick Access"), layout: GridLayout(columns: 4, rows: 4, fields: [
            action(.spotlight, 0, 0), action(.downloads, 1, 0), action(.quickNote, 2, 0), action(.switchPreset, 3, 0),
        ] + quickAccessRow)),
        // Vier Felder mit je drei Aktionen. Die unteren vier Fünftel bleiben frei.
        GridPreset(id: "builtin.action-bar", name: String(localized: "Action Bar"), layout: GridLayout(columns: 5, rows: 5, fields: [
            action(.playPause, 0, 0, firstClick: .nextTrack, secondClick: .previousTrack),
            action(.find, 1, 0, firstClick: .undo, secondClick: .redo),
            action(.copy, 2, 0, firstClick: .paste, secondClick: .pastePlain),
            action(.screenshotArea, 3, 0, firstClick: .screenshotCopy, secondClick: .screenshotTools),
            action(.switchPreset, 4, 0),
        ])),
    ]

    private static var quickAccessRow: [GridField] {
        if #available(macOS 26, *) {
            // In derselben Reihenfolge wie ⌘1 bis ⌘4 in Spotlight.
            return [action(.spotlightApps, 0, 3), action(.spotlightFiles, 1, 3),
                    action(.spotlightActions, 2, 3), action(.spotlightClipboard, 3, 3)]
        }
        return [action(.launchpad, 0, 3), action(.appWindows, 1, 3),
                action(.controlCenter, 2, 3), action(.notifications, 3, 3)]
    }

    private static func slider(
        _ function: GridField.Function, _ column: Int, _ row: Int, width: Int = 1, height: Int = 1
    ) -> GridField {
        GridField(
            area: GridArea(column: column, row: row, columns: width, rows: height),
            function: function, isHorizontal: width > height)
    }

    private static func action(
        _ action: MacroAction, _ column: Int, _ row: Int, width: Int = 1, height: Int = 1
    ) -> GridField {
        GridField(area: GridArea(column: column, row: row, columns: width, rows: height), action: action)
    }

    private static func action(
        _ kind: MacroKind, _ column: Int, _ row: Int, width: Int = 1, height: Int = 1,
        firstClick: MacroKind? = nil, secondClick: MacroKind? = nil
    ) -> GridField {
        var field = action(MacroAction(kind: kind), column, row, width: width, height: height)
        if let firstClick { field.setAction(MacroAction(kind: firstClick), at: 1, grams: 0) }
        if let secondClick { field.setAction(MacroAction(kind: secondClick), at: 2, grams: 0) }
        return field
    }
}

/// Die Größen beziehen sich auf das ganze Raster, auch wenn nur der Rand belegt ist.
enum PresetSize: String, CaseIterable {
    case small, medium, large, other

    init(_ layout: GridLayout) {
        switch (layout.columns, layout.rows) {
        case (4, 3): self = .small
        case (6, 4): self = .medium
        case (10, 6): self = .large
        default: self = .other
        }
    }

    var title: String {
        switch self {
        case .small: return String(localized: "Small")
        case .medium: return String(localized: "Medium")
        case .large: return String(localized: "Large")
        case .other: return String(localized: "Other")
        }
    }
}

extension GridLayout {
    var dimensions: String { "\(columns) × \(rows)" }
}

extension GridPreset {
    struct Group: Identifiable {
        let id: PresetSize
        let presets: [GridPreset]
    }

    // Die Reihenfolge in builtIn bleibt für den Standard und die Migration erhalten.
    static let groups: [Group] = PresetSize.allCases.compactMap { size in
        let presets = builtIn.filter { PresetSize($0.layout) == size }.sorted {
            $0.layout.columns * $0.layout.rows < $1.layout.columns * $1.layout.rows
        }
        return presets.isEmpty ? nil : Group(id: size, presets: presets)
    }
    static let sortedBuiltIns = groups.flatMap(\.presets)
}

extension SettingsData {
    /// Die eigenen zuerst.
    var allPresets: [GridPreset] { presets + GridPreset.sortedBuiltIns }

    /// Das gewählte Preset, wie es zuletzt gespeichert wurde.
    var preset: GridPreset { allPresets.first { $0.id == presetID } ?? GridPreset.builtIn[0] }

    /// Das aktive Raster samt ungespeicherter Änderungen. Die bleiben je Preset erhalten,
    /// denn beim Wechsel per Geste kann niemand nach dem Speichern fragen.
    var grid: GridLayout {
        get { layout(of: preset) }
        set {
            let original = preset
            let changed = !newValue.matches(original.layout)
            if original.isBuiltIn {
                guard changed else { return }
                // Die Feld-IDs bleiben beim Kopieren erhalten, auch mitten im Ziehen.
                // Erst „Sichern“ übernimmt die Änderung in die Basis der eigenen Kopie.
                duplicatePreset(original.id)
            }
            drafts[presetID] = changed ? newValue : nil
        }
    }

    var isEdited: Bool { drafts[preset.id] != nil }

    func layout(of preset: GridPreset) -> GridLayout { drafts[preset.id] ?? preset.layout }

    /// Das nächste in der Reihenfolge der Liste, nach dem letzten wieder das erste.
    var nextPreset: GridPreset {
        let all = allPresets
        let index = all.firstIndex { $0.id == preset.id } ?? 0
        return all[(index + 1) % all.count]
    }

    /// Nur eigene Presets haben Entwürfe.
    mutating func savePreset() {
        guard let index = presets.firstIndex(where: { $0.id == presetID }) else { return }
        presets[index].layout = grid
        drafts[presetID] = nil
    }

    mutating func savePreset(as name: String) {
        let copy = GridPreset(name: name, layout: grid)
        drafts[preset.id] = nil
        presets.append(copy)
        presetID = copy.id
    }

    /// Kopiert, was gerade zu sehen ist. Ungesicherte Änderungen am Original bleiben dort.
    mutating func duplicatePreset(_ id: String) {
        guard let original = allPresets.first(where: { $0.id == id }) else { return }
        let copy = appendCopy(of: original, layout: layout(of: original))
        presetID = copy.id
    }

    private mutating func appendCopy(of original: GridPreset, layout: GridLayout) -> GridPreset {
        let copy = GridPreset(name: freeName(original.name), layout: layout)
        presets.append(copy)
        return copy
    }

    /// Frühere Versionen legten Entwürfe direkt auf die Vorlagen. Kürzel und Wechsel
    /// sollen weiterhin das angepasste Raster öffnen, auch wenn es gerade inaktiv ist.
    @discardableResult
    mutating func migrateBuiltInDrafts() -> Bool {
        var migrated = false
        for original in GridPreset.builtIn {
            guard let layout = drafts.removeValue(forKey: original.id) else { continue }
            migrated = true
            guard !layout.matches(original.layout) else { continue }
            let copy = appendCopy(of: original, layout: layout)
            if presetID == original.id { presetID = copy.id }
            if let shortcut = presetShortcuts.removeValue(forKey: original.id) {
                presetShortcuts[copy.id] = shortcut
            }
            updatePresetLinks(from: original.id, to: copy)
        }
        return migrated
    }

    mutating func revertPreset() { drafts[preset.id] = nil }

    mutating func addEmptyPreset(named name: String) {
        let empty = GridPreset(name: name, layout: GridLayout())
        presets.append(empty)
        presetID = empty.id
    }

    mutating func renamePreset(_ id: String, to name: String) {
        guard let index = presets.firstIndex(where: { $0.id == id }) else { return }
        presets[index].name = name
        updatePresetLinks(from: id, to: presets[index])
    }

    private mutating func updatePresetLinks(from id: String, to target: GridPreset) {
        // Aktionen merken sich den Namen, um ihn ohne Zugriff auf die Presets zu zeigen.
        func update(_ action: inout MacroAction) {
            guard action.kind == .switchPreset, action.parameter == id else { return }
            action.parameter = target.id
            action.customTitle = target.name
        }
        func update(_ layout: inout GridLayout) {
            for index in layout.fields.indices {
                update(&layout.fields[index].action)
                for level in layout.fields[index].levels.indices {
                    update(&layout.fields[index].levels[level].action)
                }
            }
        }
        for index in presets.indices { update(&presets[index].layout) }
        for key in Array(drafts.keys) { update(&drafts[key]!) }
    }

    mutating func deletePreset(_ id: String) {
        presets.removeAll { $0.id == id }
        drafts[id] = nil
        presetShortcuts[id] = nil
        if presetID == id { presetID = GridPreset.builtIn[0].id }
    }

    /// Dasselbe Kürzel kann nur zu einem Preset gehören, das neue gewinnt.
    mutating func setShortcut(_ shortcut: KeyShortcut?, for id: String) {
        if let shortcut {
            presetShortcuts = presetShortcuts.filter {
                $0.value.keyCode != shortcut.keyCode || $0.value.flags != shortcut.flags
            }
        }
        presetShortcuts[id] = shortcut
    }

    /// Ein noch freier Name, etwa „Medien 2“.
    func freeName(_ base: String) -> String {
        let names = Set(allPresets.map(\.name))
        guard names.contains(base) else { return base }
        return (2...).lazy.map { "\(base) \($0)" }.first { !names.contains($0) } ?? base
    }
}
