import AppKit
import GestureCore

/// Zeigt einzelne Oberflächen ohne Trackpad, z. B. `--demo grid`. Damit prüft der
/// automatische Build, dass alles richtig gezeichnet wird.
@MainActor
enum Demo {
    private static let hud = HUDController()
    private static let chooser = PresetChooser()
    private static let runner = MacroRunner()

    /// Prüft die Funktionen und die mitgelieferten Presets ohne Gesten auszulösen.
    private static func check() {
        var problems: [String] = []
        for kind in MacroKind.allCases {
            if NSImage(systemSymbolName: kind.symbol, accessibilityDescription: nil) == nil {
                problems.append("Symbol fehlt: \(kind.symbol)")
            }
            if case .character(let character)? = kind.keyCombo?.key, character != "+",
               KeyLayout.keyCode(for: character) == nil {
                problems.append("Taste fehlt: \(character)")
            }
        }
        let presets = GridPreset.builtIn
        let selectable = MacroKind.selectable
        var ids = Set<String>()
        for preset in presets {
            if !ids.insert(preset.id).inserted { problems.append("Doppelte Preset-ID: \(preset.id)") }
            if !preset.layout.fields.contains(where: \.opensChooser) {
                problems.append("\(preset.name): Presetwechsel fehlt")
            }
            for action in preset.layout.fields.flatMap(\.activeActions)
                where action.kind != .nothing && !selectable.contains(action.kind) {
                problems.append("\(preset.name): \(action.kind) ist nicht verfügbar")
            }
            // Der Import prüft auch die Rastergrenzen und ob Felder einander überdecken.
            do {
                let exported = PresetSharing.document(preset, layout: preset.layout)
                let restored = try PresetDocument(data: exported.data).layout(presets: presets, strict: true)
                if !restored.matches(preset.layout) {
                    problems.append("\(preset.name): Raster nach Import verändert")
                }
            } catch {
                problems.append("\(preset.name): \(error.localizedDescription)")
            }
        }
        problems += checkPresetLibrary()
        print(problems.isEmpty ? "Geprüft: \(MacroKind.allCases.count) Funktionen, \(presets.count) Presets"
            : problems.joined(separator: "\n"))
        print("Bedienungshilfen: \(AXIsProcessTrusted() ? "erlaubt" : "fehlen")")
        print("Mikrofone: \(Microphone.available.map(\.name))")
        exit(problems.isEmpty ? 0 : 1)
    }

    /// Nur im Speicher, damit die Prüfung weder Nutzerdaten noch Preset-Dateien ändert.
    private static func checkPresetLibrary() -> [String] {
        var data = SettingsData()
        let originals = GridPreset.builtIn
        guard data.allPresets.count == originals.count,
              Set(data.allPresets.map(\.id)) == Set(originals.map(\.id)),
              GridPreset.groups.map(\.id) == [.small, .medium, .large, .other],
              PresetSize(GridLayout(columns: 4, rows: 4)) == .other
        else { return ["Vorlagen sind nicht richtig gruppiert"] }

        for original in originals {
            data.presetID = original.id
            data.grid = original.layout
            guard data.presets.isEmpty else { return ["Kopie ohne Änderung: \(original.name)"] }
            data.grid.fields.removeLast()
            let copyID = data.presetID
            data.grid.fields.removeLast()
            guard data.presets.count == 1, data.presetID == copyID, !data.preset.isBuiltIn,
                  data.drafts.count == 1, data.isEdited,
                  data.grid.fields == Array(original.layout.fields.dropLast(2)),
                  data.layout(of: original) == original.layout
            else { return ["Fehler beim Bearbeiten von \(original.name)"] }
            data.revertPreset()
            guard data.grid == original.layout else { return ["Zurücksetzen: \(original.name)"] }
            data.grid.fields.removeLast()
            let edited = data.grid
            data.savePreset()
            data.presetID = original.id
            guard data.grid == original.layout, data.presets.first?.layout == edited, data.drafts.isEmpty
            else { return ["Sichern: \(original.name)"] }
            data.deletePreset(copyID)
        }

        let source = data.preset
        var draft = source.layout
        draft.fields.removeLast()
        data.drafts[source.id] = draft
        guard data.migrateBuiltInDrafts(), data.preset.layout == draft, data.drafts.isEmpty,
              !data.migrateBuiltInDrafts(), data.presets.count == 1
        else { return ["Alter Vorlagenentwurf wurde nicht genau einmal übernommen"] }
        return []
    }

    static func run(
        _ name: String, openEditor: () -> Void, openSettings: () -> Void,
        showOnboarding: (OnboardingModel.Step) -> Void
    ) {
        switch name {
        case "editor": openEditor()
        case "settings": openSettings()
        case "volume": hud.showLevel(.volume, 0.72)
        case "brightness": hud.showLevel(.brightness, 0.55)
        case "seek":
            let sample = MediaController.NowPlaying.sample
            hud.showSeek(
                title: sample.title, position: sample.position, duration: sample.duration ?? 0)
        case "grid":
            let layout = GridPreset.builtIn[0].layout
            hud.showGrid(layout, size: .fallback, selected: layout.fields.first { $0.function == .action }?.id)
            hud.showTouches([Touch(id: 0, x: 0.2, y: 0.92)])
        case "presets":
            let data = SettingsData()
            let grid = ChoiceGrid(count: data.allPresets.count)
            chooser.show(data)
            chooser.highlight(2)
            chooser.showTouches([Touch(id: 0, x: 2.5 / Double(grid.columns), y: 1 - 0.5 / Double(grid.rows))])
        case "windows":
            let preset = GridPreset.builtIn.first { $0.id == "windows" } ?? GridPreset.builtIn[0]
            hud.showPreset(preset.name, preset.layout, size: .fallback)
        case "timer": hud.showTimer(hours: 1, minutes: 25)
        case "check": check()
        case let name where OnboardingModel.Step(rawValue: name) != nil:
            showOnboarding(OnboardingModel.Step(rawValue: name)!)
        case let name where MacroKind(rawValue: name) != nil:
            runner.onNotice = { print("Notice:", $0.text) }
            if let notice = runner.run(MacroAction(kind: MacroKind(rawValue: name)!)) {
                print("Notice:", notice.text)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { exit(0) }
        default: break
        }
    }
}
