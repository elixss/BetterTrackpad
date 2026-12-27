import Foundation
import GestureCore

/// Belegte Zellen. Zeile 0 liegt oben.
struct GridArea: Codable, Equatable {
    var column: Int
    var row: Int
    var columns = 1
    var rows = 1

    var endColumn: Int { column + columns }
    var endRow: Int { row + rows }

    func contains(column: Int, row: Int) -> Bool {
        (self.column..<endColumn).contains(column) && (self.row..<endRow).contains(row)
    }

    func intersects(_ other: GridArea) -> Bool {
        column < other.endColumn && other.column < endColumn
            && row < other.endRow && other.row < endRow
    }

    /// Das Rechteck zwischen zwei Zellen, egal in welcher Richtung gezogen wurde.
    static func spanning(_ a: GridCell, _ b: GridCell) -> GridArea {
        GridArea(
            column: min(a.column, b.column), row: min(a.row, b.row),
            columns: abs(a.column - b.column) + 1, rows: abs(a.row - b.row) + 1)
    }
}

struct GridCell: Equatable {
    var column: Int
    var row: Int
}

/// Eine weitere Aktion auf demselben Feld, die ab einem höheren Druck gilt.
struct PressureLevel: Codable, Equatable, Identifiable {
    var id = UUID()
    /// Gramm.
    var pressure: Double
    var action: MacroAction
}

struct GridField: Codable, Equatable, Identifiable {
    enum Function: String, Codable, CaseIterable, Identifiable {
        case action, volume, brightness, media, timer

        var id: String { rawValue }

        var slider: SliderFunction? {
            switch self {
            case .volume: return .volume
            case .brightness: return .brightness
            case .media: return .media
            case .action, .timer: return nil
            }
        }
    }

    var id = UUID()
    var area: GridArea
    var function = Function.action
    var action = MacroAction(kind: .missionControl)
    /// Richtung der Regler.
    var isHorizontal = false
    /// `nil` heißt: wie in den Einstellungen.
    var minimumPressure: Double?
    var levels: [PressureLevel] = []
    /// Halten löst die Aktion nach so vielen Sekunden auch ohne Abheben aus. 0 heißt aus.
    var holdDuration = 3.0
    /// Reagiert sofort, siehe `GridZone.isInstant`.
    var isInstant = false
    /// Auf welcher Klickstufe ein Regler oder der Timer beginnt. Bei Aktionen steht das in `levels`.
    var stage = 0

    static let holdDurations = 0.5...5.0
    static let maximumLevels = 2
    static let maximumLevelPressure = 200.0
    /// Näher beieinander ließen sich Stufen nicht sicher treffen.
    static let levelGap = 15.0

    /// Die Auswahl der Presets öffnet sich sofort, da passen keine Stufen dazwischen.
    var activeLevels: [PressureLevel] { function == .action && !opensChooser ? levels : [] }

    /// Je Stufe eine, auch die leeren (`MacroKind.nothing`).
    var activeActions: [MacroAction] {
        function == .action ? [action] + activeLevels.map(\.action) : []
    }

    /// Die Stufen, auf denen etwas liegt.
    var usedStages: [Int] { activeActions.indices.filter { activeActions[$0].kind != .nothing } }

    /// Wie `usedStages`, aber auch für Regler und Timer, die nur eine haben.
    var occupiedStages: [Int] { function == .action ? usedStages : [stage] }

    /// Steht für das ganze Feld, wo nur eine Aktion Platz hat.
    var mainAction: MacroAction { usedStages.first.map { activeActions[$0] } ?? action }

    /// Was bei dieser Stufe käme, wenn man auf dem Feld bleibt.
    func nearestAction(to level: Int) -> MacroAction {
        (usedStages.last { $0 <= level } ?? usedStages.first).map { activeActions[$0] } ?? action
    }

    /// Aktion bei dieser Stufe. Gibt es nur eine, gilt sie auch für den ersten Klick, wenn
    /// Auflegen nichts tut.
    func action(at level: Int, startsWithClick: Bool) -> MacroAction? {
        let actions = activeActions
        let index = startsWithClick && actions.count == 1 && level == 1 ? 0 : level
        return actions.indices.contains(index) && actions[index].kind != .nothing ? actions[index] : nil
    }

    /// Ab welchem Druck was gilt: zuerst das Feld selbst, dann seine Stufen. Der Abstand
    /// bleibt auch dann, wenn der allgemeine Druckpunkt später steigt.
    func thresholds(grams general: Double) -> [Double] {
        guard function == .action else {
            return (0..<stage).reduce(into: [minimumPressure ?? general]) { list, _ in
                list.append(min(max(list[list.count - 1] + 50, 80), Self.maximumLevelPressure))
            }
        }
        return activeLevels.reduce(into: [minimumPressure ?? general]) {
            $0.append(max($1.pressure, $0[$0.count - 1] + Self.levelGap))
        }
    }

    /// Stufen, auf denen nichts liegt, für die Gestenerkennung.
    var emptyStages: Set<Int> {
        function == .action
            ? Set(activeActions.indices.filter { activeActions[$0].kind == .nothing }) : Set(0..<stage)
    }

    /// Öffnet die Auswahl der Presets schon beim Berühren.
    var opensChooser: Bool {
        function == .action && action.kind == .switchPreset && action.parameter.isEmpty
    }

    /// Gleicher Inhalt, unabhängig von den IDs und von Angaben, die gerade nicht gelten.
    func matches(_ other: GridField) -> Bool {
        guard area == other.area, function == other.function else { return false }
        guard minimumPressure == other.minimumPressure, isInstant == other.isInstant else { return false }
        if function == .action {
            return action.matches(other.action) && (opensChooser || holdDuration == other.holdDuration)
                && activeLevels.count == other.activeLevels.count
                && zip(activeLevels, other.activeLevels).allSatisfy {
                    $0.pressure == $1.pressure && $0.action.matches($1.action)
                }
        }
        return stage == other.stage && (function.slider == nil || isHorizontal == other.isHorizontal)
    }
}

extension GridField {
    /// Tauscht zwei Stufen, eine davon darf leer sein. `false`, wenn das nicht geht.
    @discardableResult
    mutating func swapActions(_ a: Int, _ b: Int, grams general: Double) -> Bool {
        guard function == .action else {
            guard a != b, a == stage || b == stage else { return false }
            stage = a == stage ? b : a
            return true
        }
        let actions = activeActions
        func action(_ stage: Int) -> MacroAction? {
            actions.indices.contains(stage) && actions[stage].kind != .nothing ? actions[stage] : nil
        }
        guard a != b, action(a) != nil || action(b) != nil else { return false }
        var swapped = self
        swapped.setAction(action(a), at: b, grams: general)
        swapped.setAction(action(b), at: a, grams: general)
        // Die Auswahl der Presets öffnet sich beim Auflegen sofort, die übrigen Stufen
        // wären dann weg.
        guard !swapped.opensChooser || swapped.levels.isEmpty else { return false }
        self = swapped
        return true
    }

    /// Wechselt die Art des Felds und behält die Klickstufe.
    mutating func change(to new: Function, grams general: Double) {
        guard new != function else { return }
        let old = occupiedStages.first ?? 0
        let wasAction = function == .action
        function = new
        if new != .action {
            stage = old
        } else if !wasAction, usedStages.isEmpty || usedStages.first != old {
            let main = mainAction.kind == .nothing ? MacroAction(kind: .missionControl) : mainAction
            levels = []
            setAction(main, at: old, grams: general)
            if old > 0 { action = MacroAction(kind: .nothing) }
        }
    }

    /// Legt alles auf Stufen, die in den Einstellungen an sind. Was allein auf dem Feld liegt,
    /// rückt auf die nächste, sonst fällt eine ausgeschaltete Stufe weg.
    func limited(to enabled: Set<Int>, grams general: Double) -> GridField {
        let used = occupiedStages
        guard !enabled.isEmpty, let first = used.first, !used.allSatisfy(enabled.contains) else { return self }
        // Vom Auflegen auf den ersten Klick rückt die Gestenerkennung selbst.
        if used == [0], enabled.contains(1) { return self }
        var copy = self
        if used.contains(where: enabled.contains) {
            // Das Auflegen übergeht die Gestenerkennung schon selbst.
            for stage in used where stage > 0 && !enabled.contains(stage) {
                copy.setAction(nil, at: stage, grams: general)
            }
        } else {
            let sorted = enabled.sorted()
            let target = sorted.first { $0 > first } ?? sorted[sorted.count - 1]
            if function == .action {
                let action = activeActions[first]
                for stage in used.reversed() { copy.setAction(nil, at: stage, grams: general) }
                copy.setAction(action, at: target, grams: general)
            } else {
                copy.stage = target
            }
        }
        return copy
    }

    /// Dasselbe Feld mit eigenen IDs.
    func copy(to area: GridArea) -> GridField {
        var copy = self
        copy.id = UUID()
        copy.area = area
        copy.action = MacroAction(copying: action)
        copy.levels = levels.map { PressureLevel(pressure: $0.pressure, action: MacroAction(copying: $0.action)) }
        return copy
    }

    /// Legt eine Aktion auf eine Stufe. `nil` macht sie leer, die übrigen bleiben, wo sie sind.
    mutating func setAction(_ new: MacroAction?, at stage: Int, grams general: Double) {
        let new = new ?? MacroAction(kind: .nothing)
        while levels.count < stage { addLevel(MacroAction(kind: .nothing), grams: general) }
        if stage == 0 { action = new } else { levels[stage - 1].action = new }
        while levels.last?.action.kind == .nothing { levels.removeLast() }
    }

    mutating func addLevel(_ action: MacroAction, grams general: Double) {
        // Mit so viel Abstand trifft man die Stufen auch ohne Übung.
        let pressure = max((thresholds(grams: general).last ?? 0) + 50, 80)
        levels.append(PressureLevel(pressure: min(pressure, Self.maximumLevelPressure), action: action))
    }

    /// Wie bei `SettingsData`: Ältere Presets kennen neue Angaben noch nicht.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(UUID.self, forKey: .id),
            area: try values.decode(GridArea.self, forKey: .area),
            function: try values.decode(Function.self, forKey: .function),
            action: try values.decode(MacroAction.self, forKey: .action),
            isHorizontal: try values.decode(Bool.self, forKey: .isHorizontal),
            minimumPressure: try values.decodeIfPresent(Double.self, forKey: .minimumPressure),
            levels: try values.decodeIfPresent([PressureLevel].self, forKey: .levels) ?? [],
            holdDuration: try values.decodeIfPresent(Double.self, forKey: .holdDuration) ?? 3,
            isInstant: try values.decodeIfPresent(Bool.self, forKey: .isInstant) ?? false,
            stage: min(max(try values.decodeIfPresent(Int.self, forKey: .stage) ?? 0, 0), Self.maximumLevels))
    }
}

struct GridLayout: Codable, Equatable {
    var columns = 4
    var rows = 3
    var fields: [GridField] = []

    /// Auch die Reihenfolge der Felder ist egal, denn sie überschneiden sich nie.
    func matches(_ other: GridLayout) -> Bool {
        columns == other.columns && rows == other.rows && fields.count == other.fields.count
            && fields.allSatisfy { field in other.fields.contains(where: field.matches) }
    }

    /// Kleiner darf das Raster nicht werden, sonst fielen belegte Felder heraus.
    var allowedColumns: ClosedRange<Int> { (fields.map(\.area.endColumn).max() ?? 1)...10 }
    var allowedRows: ClosedRange<Int> { (fields.map(\.area.endRow).max() ?? 1)...8 }

    func field(at cell: GridCell) -> GridField? {
        fields.first { $0.area.contains(column: cell.column, row: cell.row) }
    }

    /// Jedes bekommt Platz und Größe des anderen.
    mutating func swapAreas(_ a: UUID, _ b: UUID) {
        guard let first = fields.firstIndex(where: { $0.id == a }),
              let second = fields.firstIndex(where: { $0.id == b })
        else { return }
        (fields[first].area, fields[second].area) = (fields[second].area, fields[first].area)
    }

    func isFree(_ area: GridArea, except id: UUID? = nil) -> Bool {
        area.column >= 0 && area.row >= 0 && area.endColumn <= columns && area.endRow <= rows
            && !fields.contains { $0.id != id && $0.area.intersects(area) }
    }

    /// Der nächste freie Platz für eine Kopie: gleich groß, sonst eine einzelne Zelle.
    func areaForCopy(of area: GridArea) -> GridArea? {
        func nearest(_ width: Int, _ height: Int) -> GridArea? {
            (0..<rows).flatMap { row in
                (0..<columns).map { GridArea(column: $0, row: row, columns: width, rows: height) }
            }
            .filter { isFree($0) }
            .min { distance($0) < distance($1) }
        }
        func distance(_ other: GridArea) -> Int {
            abs(other.column - area.column) + abs(other.row - area.row)
        }
        return nearest(area.columns, area.rows) ?? nearest(1, 1)
    }

    var firstFreeCell: GridCell? {
        for row in 0..<rows {
            for column in 0..<columns where field(at: GridCell(column: column, row: row)) == nil {
                return GridCell(column: column, row: row)
            }
        }
        return nil
    }

    /// Für die Gestenerkennung, in derselben Reihenfolge wie `fields`.
    func zones(thresholds: (GridField) -> [Double] = { _ in [0] }) -> [GridZone] {
        fields.map { field in
            let thresholds = thresholds(field)
            let area = field.area
            let (width, height) = (Double(columns), Double(rows))
            let kind: GridZone.Kind
            if let slider = field.function.slider {
                kind = .slider(slider, isHorizontal: field.isHorizontal)
            } else {
                kind = field.function == .timer ? .timer : field.opensChooser ? .chooser : .action
            }
            return GridZone(
                x: Double(area.column) / width...Double(area.endColumn) / width,
                y: 1 - Double(area.endRow) / height...1 - Double(area.row) / height,
                kind: kind, minimumPressure: thresholds[0], levels: Array(thresholds.dropFirst()),
                emptyLevels: field.emptyStages,
                holdDuration: kind == .action && field.holdDuration > 0 ? field.holdDuration : nil,
                isInstant: field.isInstant)
        }
    }
}
