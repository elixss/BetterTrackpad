import CoreGraphics
import Foundation
import GestureCore

enum ModifierKey: String, Codable, CaseIterable, Identifiable {
    case command, option, control, shift, fn

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .command: return "command"
        case .option: return "option"
        case .control: return "control"
        case .shift: return "shift"
        case .fn: return "globe"
        }
    }

    var title: String {
        switch self {
        case .command: return String(localized: "Command")
        case .option: return String(localized: "Option")
        case .control: return String(localized: "Control")
        case .shift: return String(localized: "Shift")
        case .fn: return String(localized: "Fn")
        }
    }

    var flag: CGEventFlags {
        switch self {
        case .command: return .maskCommand
        case .option: return .maskAlternate
        case .control: return .maskControl
        case .shift: return .maskShift
        case .fn: return .maskSecondaryFn
        }
    }
}

enum MediaMode: String, Codable, CaseIterable, Identifiable {
    case automatic, arrowKeys

    var id: String { rawValue }
}

/// Wie ein Feld mehrere Aktionen unterscheidet.
enum PressureMode: String, Codable {
    /// Gar nicht, jedes Feld hat nur eine.
    case off
    /// An den Klicks des Trackpads: aufgelegt, erster und zweiter Klick.
    case clicks
    /// Am Druck in Gramm. Experimentell.
    case grams
}

/// Was ein bloß aufgelegter Finger bewirkt.
enum RestMode: String, Codable {
    case starts
    /// Nur, wenn er schwer genug aufliegt.
    case startsWithWeight
    /// Nichts, erst der erste Klick zählt.
    case ignored
}

/// Womit neue Felder beginnen.
struct FieldDefaults: Codable, Equatable {
    /// 0 ist das Auflegen, 1 und 2 sind die Klicks.
    var stage = 1
    /// Wie `GridField.holdDuration`.
    var holdDuration = 3.0
    var isInstant = false
    /// Nur mit `PressureMode.grams`. `nil` heißt: wie in den Einstellungen.
    var minimumPressure: Double?
}

struct SettingsData: Codable, Equatable {
    var isEnabled = true
    var modifiers: Set<ModifierKey> = [.command]
    var sensitivity = 1.0
    var haptics = true
    var mediaMode = MediaMode.automatic
    var activation = Activation.key
    var restDuration = GestureEngine.keyRestDuration
    var pressureMode = PressureMode.clicks
    /// Mit `PressureMode.grams` regelt das allein `minimumPressure`.
    var restMode = RestMode.starts
    /// In Gramm, 0 heißt aus. Gilt mit `PressureMode.grams` und `RestMode.startsWithWeight`.
    var minimumPressure = 0.0
    /// An einer leeren Stelle gedrückt halten zeigt alle Aktionen des Presets.
    var browsesOnEmptySpot = true
    /// Sekunden, bis ein Regler oder ein Feld ohne passende Stufe beginnt, zu dem man geschoben hat.
    var pendingDuration = GestureEngine.standardPendingDuration
    /// Mit Haltetaste, siehe `delay`. 0 heißt sofort.
    var pressDelay = 0.0
    /// Ausgeschaltete Klicks, 1 und 2. Das Auflegen schaltet `restMode` aus.
    var disabledClicks: Set<Int> = []
    var fieldDefaults = FieldDefaults()
    /// Bundle-IDs der Apps, in denen Gesten und Preset-Kürzel nichts tun.
    var excludedApps: [String] = []
    var showsInDock = true
    /// Ob Agenten über MCP zugreifen dürfen. Lässt sich nur in der App selbst ändern.
    var agentAccess = false
    var transparency = GlassTransparency.standard
    /// Nur die eigenen, die mitgelieferten stehen in `GridPreset.builtIn`.
    var presets: [GridPreset] = []
    var presetID = GridPreset.builtIn[0].id
    /// Ungespeicherte Änderungen an eigenen Presets, auch über Neustarts hinweg.
    var drafts: [String: GridLayout] = [:]
    /// Je Preset ein Kürzel, das in jeder App gilt.
    var presetShortcuts: [String: KeyShortcut] = [:]

    /// So lange muss man eine Stufe halten, bis sie gilt. Ohne Haltetaste schützt das auch vor
    /// Versehen, deshalb hat jeder Modus seinen eigenen Wert.
    var delay: Double {
        get { activation == .rest ? restDuration : pressDelay }
        set { if activation == .rest { restDuration = newValue } else { pressDelay = newValue } }
    }

    /// Unter 0,3 s. Im Gramm-Modus gibt es kein Auflegen, das sich
    /// ausschalten ließe.
    var hasShortRest: Bool {
        activation == .rest && restMode != .ignored && pressureMode != .grams && restDuration < 0.295
    }

    var startsWithClick: Bool { restMode == .ignored && pressureMode != .grams }

    /// Die Stufen, die in den Einstellungen an sind.
    var enabledStages: Set<Int> {
        let enabled = Set(0...GridField.maximumLevels)
            .subtracting(disabledClicks).subtracting(startsWithClick ? [0] : [])
        return enabled.isEmpty ? [1] : enabled
    }

    /// Schaltet eine Stufe ein oder aus. Eine muss bleiben.
    mutating func setStage(_ stage: Int, isOn: Bool) {
        guard isOn || enabledStages != [stage] else { return }
        if stage == 0 {
            restMode = isOn ? .starts : .ignored
        } else if isOn {
            disabledClicks.remove(stage)
        } else {
            disabledClicks.insert(stage)
        }
    }

    /// Das Raster, wie es gerade gilt: ohne weitere Aktionen, wenn die ausgeschaltet sind.
    var activeGrid: GridLayout {
        var grid = grid
        if pressureMode != .off, enabledStages.count <= GridField.maximumLevels {
            grid.fields = grid.fields.map { $0.limited(to: enabledStages, grams: minimumPressure) }
        }
        if pressureMode == .off {
            for index in grid.fields.indices {
                grid.fields[index].action = grid.fields[index].mainAction
                grid.fields[index].levels = []
                grid.fields[index].stage = 0
            }
        }
        return grid
    }

    /// Ab welchem Druck die Aktionen eines Felds gelten: als Klickstufe oder in Gramm.
    func thresholds(of field: GridField) -> [Double] {
        switch pressureMode {
        case .off: return [0]
        case .clicks:
            return (0...(field.function == .action ? field.activeLevels.count : field.stage)).map(Double.init)
        case .grams: return field.thresholds(grams: minimumPressure)
        }
    }

    /// Alles, was sich gerade auslösen lässt.
    var activeActions: [MacroAction] { activeGrid.fields.flatMap(\.activeActions) }
}

extension SettingsData {
    /// Fehlende Felder behalten ihren Standardwert. Sonst würde jede neue Einstellung
    /// nach einem Update alle gespeicherten zurücksetzen.
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, into value: inout T) throws {
            value = try values.decodeIfPresent(T.self, forKey: key) ?? value
        }
        try read(.isEnabled, into: &isEnabled)
        try read(.modifiers, into: &modifiers)
        try read(.sensitivity, into: &sensitivity)
        try read(.haptics, into: &haptics)
        try read(.mediaMode, into: &mediaMode)
        try read(.activation, into: &activation)
        try read(.restDuration, into: &restDuration)
        try read(.pendingDuration, into: &pendingDuration)
        try read(.pressDelay, into: &pressDelay)
        try read(.disabledClicks, into: &disabledClicks)
        try read(.fieldDefaults, into: &fieldDefaults)
        try read(.pressureMode, into: &pressureMode)
        try read(.restMode, into: &restMode)
        try read(.minimumPressure, into: &minimumPressure)
        try read(.browsesOnEmptySpot, into: &browsesOnEmptySpot)
        try read(.showsInDock, into: &showsInDock)
        try read(.agentAccess, into: &agentAccess)
        try read(.transparency, into: &transparency)
        guard values.contains(.presetID) else {
            (presets, presetID) = try OldSettings(from: decoder).migrated()
            return
        }
        try read(.excludedApps, into: &excludedApps)
        try read(.presets, into: &presets)
        try read(.presetID, into: &presetID)
        try read(.drafts, into: &drafts)
        try read(.presetShortcuts, into: &presetShortcuts)
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let delays = 0.0...1.5
    static let pendingDurations = 0.0...5
    /// Endet unter der Kraft eines festen Klicks, sonst käme der Klick der Geste zuvor.
    static let pressures = 0.0...100
    private static let key = "settings"

    @Published var data: SettingsData {
        didSet {
            guard data != oldValue else { return }
            if isPersistent { save() }
            onChange?()
        }
    }
    var onChange: (() -> Void)?
    private let isPersistent: Bool
    @Published private(set) var canUndoAgentChanges = UserDefaults.standard.data(forKey: agentBackupKey) != nil
    private var agentBackupDate = Date.distantPast
    private static let agentBackupKey = "settingsBeforeAgent"

    /// Zum Üben: bleibt im Speicher und berührt die echten Einstellungen nicht.
    init(practice data: SettingsData) {
        isPersistent = false
        self.data = data
    }

    init() {
        isPersistent = true
        let stored = UserDefaults.standard.data(forKey: Self.key)
        var loaded = stored.flatMap { try? JSONDecoder().decode(SettingsData.self, from: $0) }
            ?? SettingsData()
        let migratedDrafts = loaded.migrateBuiltInDrafts()
        data = loaded
        // Gleich speichern, sonst bekämen übernommene Presets bei jedem Start neue IDs.
        // Die alte Fassung bleibt als Sicherung liegen.
        if let stored, !Self.hasPresets(stored) {
            UserDefaults.standard.set(stored, forKey: "settingsBeforePresets")
            save()
        } else if migratedDrafts {
            save()
        }
    }

    private static func hasPresets(_ stored: Data) -> Bool {
        let object = try? JSONSerialization.jsonObject(with: stored) as? [String: Any]
        return object?["presetID"] != nil
    }

    var engineConfig: EngineConfig {
        EngineConfig(
            grid: data.activeGrid.zones(thresholds: data.thresholds), choices: ChoiceGrid(count: data.allPresets.count),
            sensitivity: data.sensitivity, activation: data.activation, restDuration: data.restDuration,
            browsePressure: data.browsesOnEmptySpot
                ? data.pressureMode == .grams
                    ? max(data.minimumPressure, GestureEngine.minimumBrowsePressure) : 1
                : nil,
            minimumWeight: data.restMode == .startsWithWeight && data.pressureMode != .grams
                ? data.minimumPressure : 0,
            startsWithClick: data.startsWithClick, pendingDuration: data.pendingDuration,
            pressDelay: data.delay, allowsClicks: data.pressureMode != .grams)
    }

    /// Was auf diesem Trackpad geht.
    var pressureMode: PressureMode { MultitouchMonitor.shared.sensesPressure ? data.pressureMode : .off }

    /// Ob bloßes Auflegen nicht genügt.
    var needsPressure: Bool {
        if data.startsWithClick { return true }
        let isWeighed = data.restMode == .startsWithWeight || data.pressureMode == .grams
        return isWeighed && data.minimumPressure > 0 && MultitouchMonitor.shared.sensesPressure
    }

    /// Leer, wenn das Trackpad keinen Druck misst.
    func thresholds(of field: GridField) -> [Double] {
        guard MultitouchMonitor.shared.sensesPressure else { return [] }
        return data.thresholds(of: field)
    }

    /// Vor jeder Änderung durch einen Agenten. Was kurz hintereinander kommt, gehört zusammen
    /// und lässt sich auch nur zusammen zurücknehmen.
    func backUpForAgent() {
        defer { agentBackupDate = Date() }
        guard Date().timeIntervalSince(agentBackupDate) > 600,
              let encoded = try? JSONEncoder().encode(data)
        else { return }
        UserDefaults.standard.set(encoded, forKey: Self.agentBackupKey)
        canUndoAgentChanges = true
    }

    func undoAgentChanges() {
        guard let stored = UserDefaults.standard.data(forKey: Self.agentBackupKey),
              var old = try? JSONDecoder().decode(SettingsData.self, from: stored)
        else { return }
        old.migrateBuiltInDrafts()
        old.agentAccess = data.agentAccess
        UserDefaults.standard.removeObject(forKey: Self.agentBackupKey)
        canUndoAgentChanges = false
        agentBackupDate = .distantPast
        data = old
    }

    var modifierFlags: CGEventFlags {
        data.modifiers.reduce(into: CGEventFlags()) { $0.insert($1.flag) }
    }

    /// Mindestens eine Taste muss bleiben, sonst ließe sich mit „Taste halten“ nichts auslösen.
    func toggle(_ modifier: ModifierKey) {
        if data.modifiers.contains(modifier) {
            if data.modifiers.count > 1 { data.modifiers.remove(modifier) }
        } else {
            data.modifiers.insert(modifier)
        }
    }

    /// Gibt die ID des neuen Felds zurück.
    func addField(_ area: GridArea) -> UUID? {
        guard data.grid.isFree(area) else { return nil }
        var field = GridField(area: area)
        // Regler laufen entlang der langen Seite.
        field.isHorizontal = area.columns > area.rows
        let defaults = data.fieldDefaults
        field.holdDuration = defaults.holdDuration
        field.isInstant = defaults.isInstant
        if data.pressureMode == .grams { field.minimumPressure = defaults.minimumPressure }
        if pressureMode != .off, defaults.stage > 0 {
            let action = field.action
            field.setAction(action, at: defaults.stage, grams: data.minimumPressure)
            field.action = MacroAction(kind: .nothing)
        }
        data.grid.fields.append(field)
        return field.id
    }

    /// Gibt die ID der Kopie zurück, `nil` ohne freien Platz.
    func duplicateField(_ id: UUID) -> UUID? {
        guard let field = data.grid.fields.first(where: { $0.id == id }),
              let area = data.grid.areaForCopy(of: field.area)
        else { return nil }
        let copy = field.copy(to: area)
        data.grid.fields.append(copy)
        return copy.id
    }

    func removeField(_ id: UUID) {
        data.grid.fields.removeAll { $0.id == id }
    }

    private func save() {
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        UserDefaults.standard.set(encoded, forKey: Self.key)
    }
}
