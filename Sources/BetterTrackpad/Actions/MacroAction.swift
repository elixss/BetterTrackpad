import CoreGraphics
import Foundation

struct KeyShortcut: Codable, Equatable {
    var keyCode: UInt16
    var flags: UInt64
    /// Gespeichert auf Englisch, damit ein Sprachwechsel nichts verändert.
    var label: String

    var localizedLabel: String {
        label.replacingOccurrences(of: "Space", with: String(localized: "Space"))
    }
}

struct MacroAction: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: MacroKind
    /// App-Pfad, Adresse, Kurzbefehl-Name, Terminal-Befehl, Mikrofon oder Preset.
    var parameter = ""
    var shortcut: KeyShortcut?
    var customTitle = ""

    var title: String {
        if kind == .muteMicrophone, parameter == Microphone.allID {
            return String(localized: "All Microphones")
        }
        if !customTitle.isEmpty { return customTitle }
        switch kind {
        case .openApp where !parameter.isEmpty:
            // Der Name in der Sprache der App, etwa „Notizen“ statt „Notes“.
            return FileManager.default.displayName(atPath: parameter)
                .replacingOccurrences(of: ".app", with: "")
        case .openURL where !parameter.isEmpty:
            return URL(string: parameter)?.host() ?? parameter
        case .runShortcut where !parameter.isEmpty:
            return parameter
        case .switchPreset:
            // Eigene Presets stehen in `customTitle`.
            if parameter == Self.nextPreset { return String(localized: "Next Preset") }
            return GridPreset.builtIn.first { $0.id == parameter }?.name ?? kind.title
        case .keyShortcut:
            return shortcut?.localizedLabel ?? kind.title
        default:
            return kind.title
        }
    }

    /// `parameter` für das nächste Preset. Leer öffnet die Auswahl, sonst steht dort eine ID.
    static let nextPreset = "next"

    /// Dieselbe Aktion mit eigener ID.
    init(copying other: MacroAction) {
        self = other
        id = UUID()
    }

    init(id: UUID = UUID(), kind: MacroKind, parameter: String = "", shortcut: KeyShortcut? = nil, customTitle: String = "") {
        self.id = id
        self.kind = kind
        self.parameter = parameter
        self.shortcut = shortcut
        self.customTitle = customTitle
    }

    /// Gleicher Inhalt, unabhängig von der ID.
    func matches(_ other: MacroAction) -> Bool {
        var copy = other
        copy.id = id
        return self == copy
    }

    /// Jedes Mal neu, damit gleiche Vorgaben in zwei Presets eigene IDs haben.
    static var defaults: [MacroAction] {
        [
            MacroAction(kind: .openApp, parameter: "/System/Applications/Notes.app"),
            MacroAction(kind: .screenshotArea),
            MacroAction(kind: .showDesktop),
            MacroAction(kind: .playPause),
        ]
    }
}

/// Tastenkombination, die eine Funktion an die aktive App oder das System sendet.
struct KeyCombo {
    enum Key {
        /// Feste Taste, unabhängig vom Tastaturlayout.
        case code(UInt16)
        case character(Character)
    }

    var key: Key
    var flags: CGEventFlags

    init(_ key: Key, _ flags: CGEventFlags) {
        self.key = key
        self.flags = flags
    }
}

enum MacroKind: String, Codable, CaseIterable, Identifiable {
    /// Eine leere Stufe, siehe `GridField.setAction`. Steht nie zur Auswahl.
    case nothing
    case playPause, nextTrack, previousTrack, mute, muteMicrophone
    case bold, italic, underline, strikethrough, biggerText, smallerText, pastePlain
    case copy, paste, cut, undo, redo, selectAll, save, find, emoji
    case windowLeft, windowRight, windowFill, windowCenter, fullScreen, minimize, hideApp,
        closeWindow
    case showDesktop, missionControl, appWindows, launchpad, previousSpace, nextSpace
    case newTab, reopenTab, nextTab, previousTab, reload
    case screenshotArea, screenshotCopy, screenshotFull, screenshotTools
    case spotlight, spotlightApps, spotlightFiles, spotlightActions, spotlightClipboard
    case controlCenter, notifications, darkMode, keepAwake, lockScreen, displaySleep,
        forceQuit
    case quickNote, downloads, openApp, openURL
    case keyShortcut, runShortcut, runCommand, switchPreset

    var id: String { rawValue }

    /// Was sich auf diesem Mac auf ein Feld legen lässt.
    static var selectable: [MacroKind] {
        allCases.filter {
            if $0 == .nothing { return false }
            guard $0.spotlightView != nil else { return true }
            if #available(macOS 26, *) { return true }
            return false
        }
    }

    /// Spotlight hat seit macOS 26 vier Bereiche, erreichbar mit ⌘1 bis ⌘4.
    var spotlightView: Int? {
        switch self {
        case .spotlightApps: return 1
        case .spotlightFiles: return 2
        case .spotlightActions: return 3
        case .spotlightClipboard: return 4
        default: return nil
        }
    }

    enum Category: CaseIterable, Identifiable {
        case media, formatting, editing, windows, spaces, tabs, screenshots, system, open, custom

        var id: Self { self }
        var kinds: [MacroKind] { MacroKind.selectable.filter { $0.category == self } }

        var title: String {
            switch self {
            case .media: return String(localized: "Media & Sound")
            case .formatting: return String(localized: "Text Formatting")
            case .editing: return String(localized: "Edit")
            case .windows: return String(localized: "Windows")
            case .spaces: return String(localized: "Desktop & Spaces")
            case .tabs: return String(localized: "Browser & Tabs")
            case .screenshots: return String(localized: "Screenshots")
            case .system: return String(localized: "System")
            case .open: return String(localized: "Open")
            case .custom: return String(localized: "Custom")
            }
        }
    }

    var category: Category {
        switch self {
        case .playPause, .nextTrack, .previousTrack, .mute, .muteMicrophone:
            return .media
        case .bold, .italic, .underline, .strikethrough, .biggerText, .smallerText, .pastePlain:
            return .formatting
        case .copy, .paste, .cut, .undo, .redo, .selectAll, .save, .find, .emoji:
            return .editing
        case .windowLeft, .windowRight, .windowFill, .windowCenter, .fullScreen, .minimize,
            .hideApp, .closeWindow:
            return .windows
        case .showDesktop, .missionControl, .appWindows, .launchpad, .previousSpace, .nextSpace:
            return .spaces
        case .newTab, .reopenTab, .nextTab, .previousTab, .reload:
            return .tabs
        case .screenshotArea, .screenshotCopy, .screenshotFull, .screenshotTools:
            return .screenshots
        case .spotlight, .spotlightApps, .spotlightFiles, .spotlightActions, .spotlightClipboard,
            .controlCenter, .notifications, .darkMode, .keepAwake, .lockScreen,
            .displaySleep, .forceQuit:
            return .system
        case .quickNote, .downloads, .openApp, .openURL:
            return .open
        case .keyShortcut, .runShortcut, .runCommand, .switchPreset, .nothing:
            return .custom
        }
    }

    var title: String {
        switch self {
        case .playPause: return String(localized: "Play/Pause")
        case .nextTrack: return String(localized: "Next Track")
        case .previousTrack: return String(localized: "Previous Track")
        case .mute: return String(localized: "Mute")
        case .muteMicrophone: return String(localized: "Mute Mic")
        case .bold: return String(localized: "Bold")
        case .italic: return String(localized: "Italic")
        case .underline: return String(localized: "Underline")
        case .strikethrough: return String(localized: "Strikethrough")
        case .biggerText: return String(localized: "Bigger")
        case .smallerText: return String(localized: "Smaller")
        case .pastePlain: return String(localized: "Paste Plain Text")
        case .copy: return String(localized: "Copy")
        case .paste: return String(localized: "Paste")
        case .cut: return String(localized: "Cut")
        case .undo: return String(localized: "Undo")
        case .redo: return String(localized: "Redo")
        case .selectAll: return String(localized: "Select All")
        case .save: return String(localized: "Save")
        case .find: return String(localized: "Find")
        case .emoji: return String(localized: "Emoji")
        case .windowLeft: return String(localized: "Left Half")
        case .windowRight: return String(localized: "Right Half")
        case .windowFill: return String(localized: "Fill")
        case .windowCenter: return String(localized: "window.center", defaultValue: "Center")
        case .fullScreen: return String(localized: "Full Screen")
        case .minimize: return String(localized: "Minimize")
        case .hideApp: return String(localized: "Hide App")
        case .closeWindow: return String(localized: "Close")
        case .showDesktop: return String(localized: "Show Desktop")
        case .missionControl: return String(localized: "Mission Control")
        case .appWindows: return String(localized: "App Windows")
        case .launchpad: return String(localized: "All Apps")
        case .previousSpace: return String(localized: "Space Left")
        case .nextSpace: return String(localized: "Space Right")
        case .newTab: return String(localized: "New Tab")
        case .reopenTab: return String(localized: "Reopen Tab")
        case .nextTab: return String(localized: "Next Tab")
        case .previousTab: return String(localized: "Previous Tab")
        case .reload: return String(localized: "Reload")
        case .screenshotArea: return String(localized: "Screenshot")
        case .screenshotCopy: return String(localized: "Copy Screenshot")
        case .screenshotFull: return String(localized: "Full Screenshot")
        case .screenshotTools: return String(localized: "Capture Tools")
        case .nothing: return String(localized: "Nothing")
        case .spotlight: return String(localized: "Spotlight")
        case .spotlightApps: return String(localized: "Spotlight: Apps")
        case .spotlightFiles: return String(localized: "Spotlight: Files")
        case .spotlightActions: return String(localized: "Spotlight: Actions")
        case .spotlightClipboard: return String(localized: "Spotlight: Clipboard")
        case .controlCenter: return String(localized: "Control Center")
        case .notifications: return String(localized: "Notifications")
        case .darkMode: return String(localized: "Light/Dark")
        case .keepAwake: return String(localized: "Keep Awake")
        case .lockScreen: return String(localized: "Lock Screen")
        case .displaySleep: return String(localized: "Display Off")
        case .forceQuit: return String(localized: "Activity Monitor")
        case .quickNote: return String(localized: "Quick Note")
        case .downloads: return String(localized: "Downloads")
        case .openApp: return String(localized: "Open App")
        case .openURL: return String(localized: "Open Website")
        case .keyShortcut: return String(localized: "Keyboard Shortcut")
        case .runShortcut: return String(localized: "Siri Shortcut")
        case .runCommand: return String(localized: "Terminal Command")
        case .switchPreset: return String(localized: "Switch Preset")
        }
    }

    var symbol: String {
        switch self {
        case .playPause: return "playpause.fill"
        case .nextTrack: return "forward.end.fill"
        case .previousTrack: return "backward.end.fill"
        case .mute: return "speaker.slash.fill"
        case .muteMicrophone: return "mic.slash.fill"
        case .bold: return "bold"
        case .italic: return "italic"
        case .underline: return "underline"
        case .strikethrough: return "strikethrough"
        case .biggerText: return "textformat.size.larger"
        case .smallerText: return "textformat.size.smaller"
        case .pastePlain: return "textformat"
        case .copy: return "doc.on.doc"
        case .paste: return "doc.on.clipboard"
        case .cut: return "scissors"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .selectAll: return "selection.pin.in.out"
        case .save: return "square.and.arrow.down"
        case .find: return "text.magnifyingglass"
        case .emoji: return "face.smiling"
        case .windowLeft: return "rectangle.lefthalf.filled"
        case .windowRight: return "rectangle.righthalf.filled"
        case .windowFill: return "rectangle.fill"
        case .windowCenter: return "rectangle.center.inset.filled"
        case .fullScreen: return "arrow.up.left.and.arrow.down.right"
        case .minimize: return "minus.rectangle"
        case .hideApp: return "eye.slash"
        case .closeWindow: return "xmark.rectangle"
        case .showDesktop: return "menubar.dock.rectangle"
        case .missionControl: return "rectangle.3.group"
        case .appWindows: return "macwindow.on.rectangle"
        case .launchpad: return "square.grid.3x3.fill"
        case .previousSpace: return "arrow.left.square"
        case .nextSpace: return "arrow.right.square"
        case .newTab: return "plus.square.on.square"
        case .reopenTab: return "arrow.counterclockwise"
        case .nextTab: return "chevron.right.square"
        case .previousTab: return "chevron.left.square"
        case .reload: return "arrow.clockwise"
        case .screenshotArea: return "camera.viewfinder"
        case .screenshotCopy: return "rectangle.dashed.badge.record"
        case .screenshotFull: return "camera.fill"
        case .screenshotTools: return "record.circle"
        case .nothing: return "circle.dashed"
        case .spotlight: return "magnifyingglass"
        case .spotlightApps: return "square.grid.3x3.fill"
        case .spotlightFiles: return "folder.fill"
        case .spotlightActions: return "square.stack.3d.up.fill"
        case .spotlightClipboard: return "clipboard.fill"
        case .controlCenter: return "switch.2"
        case .notifications: return "bell.fill"
        case .darkMode: return "circle.lefthalf.filled"
        case .keepAwake: return "cup.and.saucer.fill"
        case .lockScreen: return "lock.fill"
        case .displaySleep: return "display"
        case .forceQuit: return "waveform.path.ecg.rectangle"
        case .quickNote: return "note.text.badge.plus"
        case .downloads: return "arrow.down.circle.fill"
        case .openApp: return "app.fill"
        case .openURL: return "globe"
        case .keyShortcut: return "keyboard"
        case .runShortcut: return "square.2.layers.3d.fill"
        case .runCommand: return "terminal.fill"
        case .switchPreset: return "rectangle.stack.fill"
        }
    }

    /// Vom System belegte Kürzel; die Kombination in `keyCombo` ist dann nur der Standard.
    var systemHotKey: SystemHotKey? {
        switch self {
        case .screenshotFull: return .screenshotFull
        case .screenshotArea: return .screenshotArea
        case .screenshotCopy: return .screenshotCopy
        case .screenshotTools: return .screenshotTools
        case .spotlight, .spotlightApps, .spotlightFiles, .spotlightActions, .spotlightClipboard:
            return .spotlight
        case .previousSpace: return .previousSpace
        case .nextSpace: return .nextSpace
        case .quickNote: return .quickNote
        default: return nil
        }
    }

    /// `nil`, wenn die Funktion nicht über Tasten läuft.
    var keyCombo: KeyCombo? {
        switch self {
        case .bold: return KeyCombo(.character("b"), .maskCommand)
        case .italic: return KeyCombo(.character("i"), .maskCommand)
        case .underline: return KeyCombo(.character("u"), .maskCommand)
        case .strikethrough: return KeyCombo(.character("x"), [.maskCommand, .maskShift])
        case .biggerText: return KeyCombo(.character("+"), .maskCommand)
        case .smallerText: return KeyCombo(.character("-"), .maskCommand)
        case .copy: return KeyCombo(.character("c"), .maskCommand)
        case .paste: return KeyCombo(.character("v"), .maskCommand)
        case .cut: return KeyCombo(.character("x"), .maskCommand)
        case .undo: return KeyCombo(.character("z"), .maskCommand)
        case .redo: return KeyCombo(.character("z"), [.maskCommand, .maskShift])
        case .selectAll: return KeyCombo(.character("a"), .maskCommand)
        case .save: return KeyCombo(.character("s"), .maskCommand)
        case .find: return KeyCombo(.character("f"), .maskCommand)
        case .emoji: return KeyCombo(.code(49), [.maskCommand, .maskControl])
        case .fullScreen: return KeyCombo(.character("f"), [.maskCommand, .maskControl])
        case .minimize: return KeyCombo(.character("m"), .maskCommand)
        case .hideApp: return KeyCombo(.character("h"), .maskCommand)
        case .closeWindow: return KeyCombo(.character("w"), .maskCommand)
        case .previousSpace: return KeyCombo(.code(123), [.maskControl, .maskSecondaryFn, .maskNumericPad])
        case .nextSpace: return KeyCombo(.code(124), [.maskControl, .maskSecondaryFn, .maskNumericPad])
        case .newTab: return KeyCombo(.character("t"), .maskCommand)
        case .reopenTab: return KeyCombo(.character("t"), [.maskCommand, .maskShift])
        case .nextTab: return KeyCombo(.code(48), .maskControl)
        case .previousTab: return KeyCombo(.code(48), [.maskControl, .maskShift])
        case .reload: return KeyCombo(.character("r"), .maskCommand)
        case .screenshotArea: return KeyCombo(.code(21), [.maskCommand, .maskShift])
        case .screenshotCopy: return KeyCombo(.code(21), [.maskCommand, .maskShift, .maskControl])
        case .screenshotFull: return KeyCombo(.code(20), [.maskCommand, .maskShift])
        case .screenshotTools: return KeyCombo(.code(23), [.maskCommand, .maskShift])
        case .spotlight, .spotlightApps, .spotlightFiles, .spotlightActions, .spotlightClipboard:
            return KeyCombo(.code(49), .maskCommand)
        case .controlCenter: return KeyCombo(.character("c"), .maskSecondaryFn)
        case .quickNote: return KeyCombo(.character("q"), .maskSecondaryFn)
        default: return nil
        }
    }
}
