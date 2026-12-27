import Foundation

/// Erklärt das Dateiformat, als README im Ordner und für Agenten über MCP. Englisch, denn das
/// verstehen alle Agenten.
@MainActor
enum PresetGuide {
    static let fields = """
        A preset is a grid of "columns" (1-10) by "rows" (1-8) cells that covers the whole trackpad. \
        Column 0, row 0 is the top left cell. Cells without a field stay normal trackpad, so leave the \
        middle free unless asked otherwise.

        Each entry in "fields":
          column, row       Position of the top left cell. Required.
          width, height     Size in cells. Default 1. Fields must not overlap.
          function          "action" (default), "volume", "brightness", "media" (skip) or "timer".
          direction         For volume, brightness and media: "vertical" or "horizontal".
          startsWith        For volume, brightness, media and timer: "rest" (default), "firstClick" or
                            "secondClick". After the click, the finger may ease off; lifting ends it.
          instant           true reacts the moment the finger touches or presses, without lifting. With
                            several actions, this applies to the firmest one. Default false.
          action            For "action": { "kind": …, "value": …, "title": … }. Runs when the finger rests and lifts.
          firstClick        Runs at the first click of the trackpad, same form as action.
          secondClick       Runs at the second, firmer click, same form as action.
                            A field needs at least one of the three, in any combination. Without
                            "action", resting a finger does nothing, which prevents accidents.
                            The user can turn stages off; get_overview says which are on.
          holdSeconds       Runs the action without lifting after 0.5-5 seconds. 0 turns it off.
          minimumGrams, firstClickGrams, secondClickGrams
                            Only used when the user measures pressure in grams (experimental).
        """

    static let example = """
        {
          "name": "Work",
          "columns": 5,
          "rows": 4,
          "fields": [
            { "column": 0, "row": 0, "action": { "kind": "openApp", "value": "Notes" },
              "firstClick": { "kind": "quickNote" } },
            { "column": 1, "row": 0, "width": 2, "action": { "kind": "keyShortcut", "value": "cmd+shift+k", "title": "Search" } },
            { "column": 3, "row": 0, "action": { "kind": "switchPreset" } },
            { "column": 4, "row": 0, "height": 4, "function": "volume", "direction": "vertical" }
          ]
        }
        """

    /// Was in `value` gehört, wo es etwas gibt.
    static func value(of kind: MacroKind) -> String? {
        switch kind {
        case .openApp: return "App name, path or bundle identifier. Required."
        case .openURL: return "Web address. Required."
        case .runShortcut: return "Name of a Siri Shortcut. Required."
        case .runCommand: return "Shell command. Required. The user has to allow it."
        case .keyShortcut: return "Keys such as cmd+shift+k, alt+space or ctrl+left. Required."
        case .switchPreset: return "ID of a preset, \"next\", or nothing to show the list of presets."
        case .muteMicrophone: return "\"all\", a microphone ID, or nothing for the current microphone."
        default: return nil
        }
    }

    static var text: String {
        let kinds = MacroKind.selectable.map { kind in
            "  " + kind.rawValue + (value(of: kind).map { "  – value: \($0)" } ?? "")
                + (kind.needsPermission ? "  (needs permission)" : "")
        }
        return """
            Better Trackpad presets

            Each .json file here is one of your own presets. Edit a file and save it: Better Trackpad
            applies the change right away while it is running, or else the next time it starts.

            - To add a preset, create a new .json file without an "id".
            - To rename a preset, change its "name". Leave its "id" alone.
            - To delete a preset, use the app. A deleted file comes back.
            - The built-in presets are not here. Create a new file to make your own version of one.
            - If a file can't be used, \(PresetFolder.errorFile) in this folder says why. The app keeps the last version that worked.
            - Terminal commands only take effect after you allow them in the app.

            Format

            \(fields)

            Kinds of actions

            Those marked “needs permission” only run once you allow them in System Settings. See the app.

            \(kinds.joined(separator: "\n"))

            Example

            \(example)

            """
    }
}
