import GestureCore
import Foundation

/// Was Agenten über MCP dürfen: Presets und Gesten anpassen. Nicht erreichbar sind der
/// Zugriff selbst, der Autostart und das Auslösen von Aktionen.
@MainActor
final class AgentTools {
    typealias Problem = PresetDocument.Problem

    private let settings: AppSettings
    /// Für einen kurzen Hinweis: Der Nutzer soll merken, wenn sich etwas ändert.
    var onChange: ((String) -> Void)?

    init(settings: AppSettings) { self.settings = settings }

    // MARK: - Beschreibung

    private static func tool(
        _ name: String, _ title: String, _ description: String, _ properties: [String: Any] = [:],
        required: [String] = [], readOnly: Bool = false, destructive: Bool = false
    ) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": properties, "additionalProperties": false]
        if !required.isEmpty { schema["required"] = required }
        return [
            "name": name, "title": title, "description": description, "inputSchema": schema,
            "annotations": [
                "readOnlyHint": readOnly, "destructiveHint": destructive, "openWorldHint": false,
            ],
        ]
    }

    private static func string(_ text: String) -> [String: Any] { ["type": "string", "description": text] }
    private static func number(_ text: String, _ range: ClosedRange<Double>) -> [String: Any] {
        ["type": "number", "description": text, "minimum": range.lowerBound, "maximum": range.upperBound]
    }
    private static func flag(_ text: String) -> [String: Any] { ["type": "boolean", "description": text] }
    private static func choice(_ text: String, _ values: [String]) -> [String: Any] {
        ["type": "string", "description": text, "enum": values]
    }

    private static let presetID = string("ID of the preset, from get_overview.")

    private static let action: [String: Any] = [
        "type": "object",
        "properties": [
            "kind": ["type": "string", "enum": MacroKind.selectable.map(\.rawValue)],
            "value": string("Depends on the kind, see list_actions."),
            "title": string("Optional name shown on the field."),
        ],
        "required": ["kind"], "additionalProperties": false,
    ]

    private static let fields: [String: Any] = [
        "type": "array",
        "description": PresetGuide.fields,
        "items": [
            "type": "object",
            "properties": [
                "column": ["type": "integer", "minimum": 0], "row": ["type": "integer", "minimum": 0],
                "width": ["type": "integer", "minimum": 1], "height": ["type": "integer", "minimum": 1],
                "function": ["type": "string", "enum": GridField.Function.allCases.map(\.rawValue)],
                "direction": ["type": "string", "enum": ["vertical", "horizontal"]],
                "action": action, "firstClick": action, "secondClick": action,
                "startsWith": ["type": "string", "enum": stages],
                "instant": ["type": "boolean"], "holdSeconds": ["type": "number"], "minimumGrams": ["type": "number"],
                "firstClickGrams": ["type": "number"], "secondClickGrams": ["type": "number"],
            ] as [String: Any],
            "required": ["column", "row"], "additionalProperties": false,
        ] as [String: Any],
    ]

    private static var layout: [String: Any] {
        [
            "name": string("Name of the preset, 1 to 60 characters."),
            "columns": ["type": "integer", "minimum": 1, "maximum": 10],
            "rows": ["type": "integer", "minimum": 1, "maximum": 8],
            "fields": fields,
        ]
    }

    static let definitions: [[String: Any]] = [
        tool("get_overview", "Get Overview",
             "Current settings, all presets with their IDs, the active preset and facts about the trackpad. Call this first.",
             readOnly: true),
        tool("get_preset", "Get Preset",
             "The grid and all fields of a preset, in the form create_preset and update_preset take.",
             ["id": presetID], required: ["id"], readOnly: true),
        tool("list_actions", "List Actions",
             "Every kind of action a field can run, what goes into its value, and which ones need the optional macOS permission.", readOnly: true),
        tool("list_apps", "List Apps", "Installed apps, for actions of the kind openApp.", readOnly: true),
        tool("list_siri_shortcuts", "List Siri Shortcuts",
             "Names of the user's Siri Shortcuts, for actions of the kind runShortcut.", readOnly: true),
        tool("create_preset", "Create Preset",
             "Creates a new preset. Terminal commands need the user's permission in the app.",
             layout.merging(["activate": flag("Switch to the new preset. Default true.")]) { $1 },
             required: ["name", "columns", "rows", "fields"]),
        tool("update_preset", "Update Preset",
             "Edits a preset. Editing a built-in preset creates a personal copy and returns its new ID. Leave out what should stay. “fields” replaces all fields, so read the preset first and send the complete list.",
             layout.merging(["id": presetID]) { $1 }, required: ["id"], destructive: true),
        tool("delete_preset", "Delete Preset", "Deletes one of the user's own presets. Only when asked to.",
             ["id": presetID], required: ["id"], destructive: true),
        tool("activate_preset", "Activate Preset", "Switches to a preset.", ["id": presetID], required: ["id"]),
        tool("set_preset_shortcut", "Set Preset Shortcut",
             "Sets the keyboard shortcut that switches to a preset from any app.",
             ["id": presetID, "keys": string("Such as ctrl+alt+1. Empty removes the shortcut.")],
             required: ["id", "keys"]),
        tool("update_settings", "Update Settings", "Changes how gestures work in all presets. Leave out what should stay.", [
            "enabled": flag("Whether gestures work at all."),
            "startWith": choice(
                "key: hold a key and touch a field. rest: rest a finger on a field, no key.",
                Activation.allCases.map(\.rawValue)),
            "keys": [
                "type": "array", "description": "Keys to hold, for startWith key.", "minItems": 1,
                "items": ["type": "string", "enum": ModifierKey.allCases.map(\.rawValue)],
            ],
            "restSeconds": number("For startWith rest: how long to hold a click stage before it counts, also when changing stages. With resting ignored it counts from the first click.", AppSettings.delays),
            "pressDelaySeconds": number("The same for startWith key, for click stages only. 0 is instant.", AppSettings.delays),
            "firstClickEnabled": flag("Whether the first click runs anything. What is alone on a field moves to another stage."),
            "secondClickEnabled": flag("Whether the second, firmer click runs anything."),
            "holdToStartSeconds": number("While the popup is open: how long to hold on volume, brightness, media, the timer or a field without an action for the current press before it starts.", AppSettings.pendingDurations),
            "excludedApps": [
                "type": "array", "items": ["type": "string"],
                "description": "Apps where gestures do nothing while they are in front: names or bundle identifiers. Replaces the whole list.",
            ],
            "resting": choice(
                "What a resting finger does. starts: starts gestures. weight: only when it weighs at least minimumGrams. nothing: gestures start with the first click, best against accidental gestures.",
                Array(restModes.keys).sorted()),
            "minimumGrams": number("Weight or pressure needed to start.", AppSettings.pressures),
            "clickStages": choice(
                "How a field tells its actions apart. clicks: by the clicks of the trackpad. grams: by pressure, experimental. off: one action per field.",
                Array(pressureModes.keys).sorted()),
            "showAllOnEmptySpot": flag("Press and hold an empty spot to see all actions."),
            "sensitivity": number("Of volume, brightness and media.", 0.4...2),
            "newFieldStartsWith": choice(
                "The click stage of fields the user adds in the app. Does not affect presets you create.", stages),
            "newFieldInstant": flag("Whether fields the user adds run the moment they are touched or pressed."),
            "newFieldHoldSeconds": number(
                "After how long fields the user adds run without lifting: 0.5-5, or 0 for never.",
                0...GridField.holdDurations.upperBound),
            "haptics": flag("Haptic feedback."),
            "transparency": number("Of windows and popups.", 0...GlassTransparency.maximum),
            "mediaSkip": choice(
                "automatic: seek in whatever is playing. arrowKeys: always send arrow keys.",
                MediaMode.allCases.map(\.rawValue)),
        ]),
    ]

    private static let stages = ["rest", "firstClick", "secondClick"]
    static let names = Set(definitions.compactMap { $0["name"] as? String })

    private static let restModes: [String: RestMode] = [
        "starts": .starts, "weight": .startsWithWeight, "nothing": .ignored,
    ]
    private static let pressureModes: [String: PressureMode] = ["off": .off, "clicks": .clicks, "grams": .grams]

    // MARK: - Aufrufen

    func call(_ name: String, _ arguments: [String: Any]) async throws -> String {
        let definition = Self.definitions.first { $0["name"] as? String == name }
        let schema = definition?["inputSchema"] as? [String: Any]
        let known = (schema?["properties"] as? [String: Any]) ?? [:]
        // Ein Tippfehler soll auffallen, statt dass scheinbar alles geklappt hat.
        if let unknown = arguments.keys.sorted().first(where: { known[$0] == nil }) {
            throw Problem("Unknown argument “\(unknown)”.")
        }
        switch name {
        case "get_overview": return try json(overview)
        case "get_preset":
            let preset = try preset(arguments)
            return String(decoding: PresetDocument(preset, layout: settings.data.layout(of: preset)).data, as: UTF8.self)
        case "list_actions": return try json(actions)
        case "list_apps": return try json(InstalledApps.all.map(\.name))
        case "list_siri_shortcuts": return try json(await SiriShortcuts.names())
        case "create_preset": return try await create(arguments)
        case "update_preset": return try await update(arguments)
        case "delete_preset": return try delete(arguments)
        case "activate_preset":
            let preset = try preset(arguments)
            change(preset.name) { $0.presetID = preset.id }
            return "“\(preset.name)” is active."
        case "set_preset_shortcut": return try setShortcut(arguments)
        case "update_settings": return try updateSettings(arguments)
        default: throw Problem("Unknown tool.")
        }
    }

    private func change(_ name: String, _ edit: (inout SettingsData) -> Void) {
        settings.backUpForAgent()
        var data = settings.data
        edit(&data)
        settings.data = data
        onChange?(name)
    }

    private func json(_ object: Any) throws -> String {
        let data = try JSONSerialization.data(
            withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        return String(decoding: data, as: UTF8.self)
    }

    private var overview: [String: Any] {
        let data = settings.data
        let monitor = MultitouchMonitor.shared
        return [
            "activePreset": data.preset.id,
            "presets": data.allPresets.map { preset -> [String: Any] in
                var entry: [String: Any] = [
                    "id": preset.id, "name": preset.name, "builtIn": preset.isBuiltIn,
                    "unsavedChanges": data.drafts[preset.id] != nil,
                ]
                entry["shortcut"] = data.presetShortcuts[preset.id].map(KeyText.text)
                if preset.isBuiltIn { entry["gridSize"] = PresetSize(preset.layout).rawValue }
                return entry
            },
            "settings": [
                "enabled": data.isEnabled, "startWith": data.activation.rawValue,
                "keys": data.modifiers.map(\.rawValue).sorted(), "restSeconds": data.restDuration,
                "pressDelaySeconds": data.pressDelay, "firstClickEnabled": !data.disabledClicks.contains(1),
                "secondClickEnabled": !data.disabledClicks.contains(2),
                "holdToStartSeconds": data.pendingDuration, "excludedApps": data.excludedApps,
                "resting": Self.restModes.first { $0.value == data.restMode }?.key ?? "",
                "minimumGrams": data.minimumPressure,
                "clickStages": Self.pressureModes.first { $0.value == data.pressureMode }?.key ?? "",
                "showAllOnEmptySpot": data.browsesOnEmptySpot, "sensitivity": data.sensitivity,
                "newFieldStartsWith": Self.stages[min(max(data.fieldDefaults.stage, 0), 2)],
                "newFieldInstant": data.fieldDefaults.isInstant,
                "newFieldHoldSeconds": data.fieldDefaults.holdDuration,
                "haptics": data.haptics, "transparency": data.transparency, "mediaSkip": data.mediaMode.rawValue,
            ] as [String: Any],
            "trackpad": [
                "connected": monitor.hasTrackpad, "widthMillimeters": monitor.trackpadSize.width.rounded(),
                "heightMillimeters": monitor.trackpadSize.height.rounded(),
                "supportsClickStages": monitor.sensesPressure,
            ] as [String: Any],
            "permission": [
                "granted": AccessPermission.isGranted, "name": AccessPermission.name,
                "note": "Optional. Only actions with needsPermission in list_actions depend on it. The user grants it in System Settings; you can't.",
            ] as [String: Any],
            "presetFolder": PresetFolder.standard.path,
        ]
    }

    private var actions: [[String: Any]] {
        MacroKind.selectable.map { kind in
            var entry: [String: Any] = ["kind": kind.rawValue, "title": kind.title]
            entry["value"] = PresetGuide.value(of: kind)
            if kind.needsPermission { entry["needsPermission"] = true }
            return entry
        }
    }

    // MARK: - Presets

    private func preset(_ arguments: [String: Any]) throws -> GridPreset {
        guard let id = arguments["id"] as? String else { throw Problem("“id” must be a string.") }
        guard let preset = settings.data.allPresets.first(where: { $0.id == id }) else {
            throw Problem("There is no preset with the ID “\(id)”. Call get_overview for the list.")
        }
        return preset
    }

    private func ownPreset(_ arguments: [String: Any]) throws -> GridPreset {
        let preset = try preset(arguments)
        guard !preset.isBuiltIn else {
            throw Problem("“\(preset.name)” is built in and can't be changed. Create a new preset instead.")
        }
        return preset
    }

    private func document(_ arguments: [String: Any]) throws -> PresetDocument {
        try PresetDocument(data: JSONSerialization.data(withJSONObject: arguments))
    }

    private func approve(_ layout: GridLayout) async throws {
        guard await ActionReview.approves(layout, in: settings.data, from: .agent) else {
            throw Problem("The user did not allow these actions. Nothing was changed.")
        }
    }

    private func create(_ arguments: [String: Any]) async throws -> String {
        let activate = arguments["activate"] ?? true
        guard let activate = activate as? Bool else { throw Problem("“activate” must be true or false.") }
        let document = try document(arguments.filter { $0.key != "activate" })
        let layout = try document.layout(presets: settings.data.allPresets, strict: true)
        try await approve(layout)
        let preset = GridPreset(name: settings.data.freeName(document.trimmedName), layout: layout)
        change(preset.name) {
            $0.presets.append(preset)
            if activate { $0.presetID = preset.id }
        }
        return "Created “\(preset.name)” with the ID \(preset.id)."
    }

    private func update(_ arguments: [String: Any]) async throws -> String {
        let old = try preset(arguments)
        // Auf dem aufbauen, was der Nutzer gerade sieht, also samt ungespeicherter Änderungen.
        let current = PresetDocument(old, layout: settings.data.layout(of: old))
        guard var merged = try JSONSerialization.jsonObject(with: current.data) as? [String: Any] else {
            throw Problem("The preset can't be read.")
        }
        merged.merge(arguments) { $1 }
        let document = try document(merged)
        let layout = try document.layout(presets: settings.data.allPresets, strict: arguments["fields"] != nil)
        if old.name == document.trimmedName, layout.matches(settings.data.layout(of: old)), old.isBuiltIn {
            return "“\(old.name)” is unchanged. No copy was created."
        }
        try await approve(layout)
        if old.isBuiltIn {
            let copy = GridPreset(name: settings.data.freeName(document.trimmedName), layout: layout)
            change(copy.name) {
                $0.presets.append(copy)
                if $0.presetID == old.id { $0.presetID = copy.id }
            }
            return "Created “\(copy.name)” in My Presets with the ID \(copy.id)."
        }
        // Während der Rückfrage kann sich die Liste geändert haben.
        guard let index = settings.data.presets.firstIndex(where: { $0.id == old.id }) else {
            throw Problem("The preset was deleted in the meantime.")
        }
        change(document.trimmedName) { $0.replacePreset(at: index, name: document.trimmedName, layout: layout) }
        return "Updated “\(document.trimmedName)”."
    }

    private func delete(_ arguments: [String: Any]) throws -> String {
        let preset = try ownPreset(arguments)
        change(preset.name) { $0.deletePreset(preset.id) }
        return "Deleted “\(preset.name)”. The user can undo this in Better Trackpad under Settings > Agents."
    }

    private func setShortcut(_ arguments: [String: Any]) throws -> String {
        let preset = try preset(arguments)
        guard let keys = arguments["keys"] as? String else { throw Problem("“keys” must be a string.") }
        guard !keys.isEmpty else {
            change(preset.name) { $0.setShortcut(nil, for: preset.id) }
            return "Removed the shortcut of “\(preset.name)”."
        }
        let shortcut = try KeyText.shortcut(keys)
        guard GlobalHotKeys.isAllowed(shortcut) else { throw Problem("Use at least cmd, alt or ctrl.") }
        GlobalHotKeys.shared.isPaused = true
        defer { GlobalHotKeys.shared.isPaused = false }
        guard GlobalHotKeys.isFree(shortcut) else { throw Problem("Another app already uses this shortcut.") }
        change(preset.name) { $0.setShortcut(shortcut, for: preset.id) }
        return "“\(preset.name)” now has the shortcut \(KeyText.text(shortcut))."
    }

    // MARK: - Einstellungen

    private func updateSettings(_ arguments: [String: Any]) throws -> String {
        guard !arguments.isEmpty else { throw Problem("Name at least one setting.") }
        var data = settings.data
        func flag(_ key: String, _ path: WritableKeyPath<SettingsData, Bool>) throws {
            guard let value = arguments[key] else { return }
            guard let value = value as? Bool else { throw Problem("“\(key)” must be true or false.") }
            data[keyPath: path] = value
        }
        func number(_ key: String, _ range: ClosedRange<Double>, _ path: WritableKeyPath<SettingsData, Double>) throws {
            guard let value = arguments[key] else { return }
            guard let value = value as? Double, range.contains(value) else {
                throw Problem("“\(key)” must be a number between \(range.lowerBound) and \(range.upperBound).")
            }
            data[keyPath: path] = value
        }
        func choice<T>(_ key: String, _ options: [String: T], _ path: WritableKeyPath<SettingsData, T>) throws {
            guard let value = arguments[key] else { return }
            guard let value = value as? String, let option = options[value] else {
                throw Problem("“\(key)” must be one of: \(options.keys.sorted().joined(separator: ", ")).")
            }
            data[keyPath: path] = option
        }
        func names<T: CaseIterable & RawRepresentable>(_: T.Type) -> [String: T] where T.RawValue == String {
            Dictionary(uniqueKeysWithValues: T.allCases.map { ($0.rawValue, $0) })
        }
        try flag("enabled", \.isEnabled)
        try flag("haptics", \.haptics)
        try flag("showAllOnEmptySpot", \.browsesOnEmptySpot)
        try number("restSeconds", AppSettings.delays, \.restDuration)
        try number("pressDelaySeconds", AppSettings.delays, \.pressDelay)
        try number("holdToStartSeconds", AppSettings.pendingDurations, \.pendingDuration)
        try number("minimumGrams", AppSettings.pressures, \.minimumPressure)
        try number("sensitivity", 0.4...2, \.sensitivity)
        try number("transparency", 0...GlassTransparency.maximum, \.transparency)
        try choice("startWith", names(Activation.self), \.activation)
        try choice("mediaSkip", names(MediaMode.self), \.mediaMode)
        try choice("resting", Self.restModes, \.restMode)
        try choice("clickStages", Self.pressureModes, \.pressureMode)
        for (stage, key) in [(1, "firstClickEnabled"), (2, "secondClickEnabled")] {
            guard let value = arguments[key] else { continue }
            guard let isOn = value as? Bool else { throw Problem("“\(key)” must be true or false.") }
            if isOn { data.disabledClicks.remove(stage) } else { data.disabledClicks.insert(stage) }
        }
        try flag("newFieldInstant", \.fieldDefaults.isInstant)
        try number("newFieldHoldSeconds", 0...GridField.holdDurations.upperBound, \.fieldDefaults.holdDuration)
        let hold = data.fieldDefaults.holdDuration
        guard hold == 0 || GridField.holdDurations.contains(hold) else {
            throw Problem("“newFieldHoldSeconds” must be 0 or between 0.5 and 5.")
        }
        try choice(
            "newFieldStartsWith", Dictionary(uniqueKeysWithValues: zip(Self.stages, 0...)), \.fieldDefaults.stage)
        guard data.disabledClicks.count < 2 || !data.startsWithClick else {
            throw Problem("At least one of resting, the first click and the second click must stay on.")
        }
        if let value = arguments["keys"] {
            let keys = (value as? [String])?.map(ModifierKey.init(rawValue:)) ?? []
            guard !keys.isEmpty, !keys.contains(nil) else {
                throw Problem("“keys” must list at least one of: "
                    + ModifierKey.allCases.map(\.rawValue).joined(separator: ", ") + ".")
            }
            data.modifiers = Set(keys.compactMap { $0 })
        }
        if let value = arguments["excludedApps"] {
            guard let names = value as? [String] else { throw Problem("“excludedApps” must be a list of app names.") }
            data.excludedApps = try names.reduce(into: []) { ids, name in
                guard let path = InstalledApps.path(for: name), let id = Bundle(path: path)?.bundleIdentifier else {
                    throw Problem("the app “\(name)” is not installed.")
                }
                if !ids.contains(id) { ids.append(id) }
            }
        }
        change(String(localized: "Settings")) { $0 = data }
        return "Changed: \(arguments.keys.sorted().joined(separator: ", "))."
    }
}
