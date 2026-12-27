import AppKit
import GestureCore
import SwiftUI
import UniformTypeIdentifiers

/// Alle Funktionen, nach Kategorie sortiert.
private struct MacroKindPicker: View {
    @Environment(\.showAccessInfo) private var showAccessInfo
    var select: (MacroKind) -> Void

    var body: some View {
        ForEach(MacroKind.Category.allCases) { category in
            Menu(category.title) {
                ForEach(category.kinds) { kind in
                    Button { select(kind) } label: { Label(kind.title, systemImage: kind.symbol) }
                        .badge(showAccessInfo != nil && kind.needsPermission ? Text("Needs permission") : nil)
                }
            }
        }
    }
}

extension MacroAction {
    /// Fragt nach einer App. Gibt `false` zurück, wenn abgebrochen wurde.
    @MainActor
    fileprivate mutating func chooseApp() -> Bool {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = String(localized: "Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        parameter = url.path
        customTitle = FileManager.default.displayName(atPath: url.path)
            .replacingOccurrences(of: ".app", with: "")
        return true
    }
}

/// Bearbeitet eine Aktion: Art, Angaben dazu und Test.
struct MacroRow: View {
    @Binding var macro: MacroAction
    var presets: [GridPreset]
    var test: () -> Void
    @Environment(\.showAccessInfo) private var showAccessInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                MacroIcon(macro: macro, size: 14)
                    .foregroundStyle(GridField.Function.action.tint)
                    .frame(width: 22)
                Menu(macro.title) {
                    MacroKindPicker(select: select)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Spacer(minLength: 0)
                Button("Test", action: test).controlSize(.small)
            }
            parameterField
            if let showAccessInfo, macro.kind.needsPermission {
                Button(action: showAccessInfo) { Label("Needs permission", systemImage: "hand.raised.fill") }
                    .buttonStyle(.plain).font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private var parameterField: some View {
        switch macro.kind {
        case .muteMicrophone:
            MicrophonePicker(macro: $macro)
        case .openApp:
            Button("Choose App…", action: chooseApp).controlSize(.small)
        case .openURL:
            TextField("e.g. youtube.com", text: $macro.parameter).textFieldStyle(.roundedBorder)
        case .runShortcut:
            SiriShortcutPicker(name: $macro.parameter)
        case .switchPreset:
            presetPicker
        case .runCommand:
            TextField("Name", text: $macro.customTitle).textFieldStyle(.roundedBorder)
            TextField(String(localized: "field.command", defaultValue: "Command"), text: $macro.parameter)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
        case .keyShortcut:
            TextField("Name (optional)", text: $macro.customTitle).textFieldStyle(.roundedBorder)
            ShortcutRecorder(shortcut: $macro.shortcut)
        default:
            EmptyView()
        }
    }

    private var presetPicker: some View {
        Picker("Preset", selection: Binding(get: { macro.parameter }, set: { id in
            macro.parameter = id
            // Eigene Namen kennt die Aktion nicht, mitgelieferte übersetzt sie selbst.
            macro.customTitle = presets.first { $0.id == id && !$0.isBuiltIn }?.name ?? ""
        })) {
            Text("Ask Each Time").tag("")
            Text("Next Preset").tag(MacroAction.nextPreset)
            Divider()
            ForEach(presets) { Text(verbatim: $0.name).tag($0.id) }
            if !["", MacroAction.nextPreset].contains(macro.parameter),
               !presets.contains(where: { $0.id == macro.parameter }) {
                Text("\(macro.customTitle) (deleted)").tag(macro.parameter)
            }
        }
        .labelsHidden()
        .controlSize(.small)
    }

    private func select(_ kind: MacroKind) {
        guard kind != macro.kind else { return }
        var changed = MacroAction(id: macro.id, kind: kind)
        if kind == .openApp, !changed.chooseApp() { return }
        macro = changed
    }

    private func chooseApp() {
        var changed = macro
        if changed.chooseApp() { macro = changed }
    }
}

private struct SiriShortcutPicker: View {
    @Binding var name: String
    @State private var names: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Siri Shortcut", selection: $name) {
                if name.isEmpty { Text("Choose Shortcut…").tag("") }
                // Auch zeigen, solange die Liste lädt oder wenn er gelöscht wurde.
                if !name.isEmpty, !names.contains(name) { Text(verbatim: name).tag(name) }
                ForEach(names, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            .labelsHidden()
            Button("Open Shortcuts App") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app"))
            }
            .controlSize(.small)
        }
        // Neu angelegte Kurzbefehle erscheinen, sobald man zurückkommt.
        .task { names = await SiriShortcuts.names() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { names = await SiriShortcuts.names() }
        }
    }
}

private struct MicrophonePicker: View {
    @Binding var macro: MacroAction
    @State private var microphones = Microphone.available

    var body: some View {
        Picker("Microphone", selection: Binding(get: { macro.parameter }, set: select)) {
            Text("Current Microphone").tag("")
            Text("All Microphones").tag(Microphone.allID)
            Divider()
            ForEach(microphones) { Text($0.name).tag($0.id) }
            if isDisconnected {
                Text("\(macro.customTitle) (not connected)").tag(macro.parameter)
            }
        }
        .labelsHidden()
        .controlSize(.small)
        // Neu verbundene Mikrofone erscheinen, sobald die Maus über der Auswahl steht.
        .onHover { if $0 { microphones = Microphone.available } }
    }

    private var isDisconnected: Bool {
        !["", Microphone.allID].contains(macro.parameter)
            && !microphones.contains { $0.id == macro.parameter }
    }

    /// Der Name steht auch in der Leiste, so lassen sich mehrere Mikrofone unterscheiden.
    private func select(_ id: String) {
        macro.parameter = id
        if id == Microphone.allID {
            macro.customTitle = "All Microphones"
        } else {
            macro.customTitle = microphones.first { $0.id == id }?.name ?? ""
        }
    }
}

/// Nimmt beim nächsten Tastendruck ein Tastenkürzel auf. Esc bricht ab.
struct ShortcutRecorder: View {
    @Binding var shortcut: KeyShortcut?
    @State private var eventMonitor: Any?

    var body: some View {
        Button {
            eventMonitor == nil ? start() : stop()
        } label: {
            Text(eventMonitor != nil ? String(localized: "Press keys now…")
                : shortcut?.localizedLabel ?? String(localized: "Record Shortcut"))
                .frame(maxWidth: .infinity)
        }
        .controlSize(.small)
        .onDisappear(perform: stop)
    }

    private func start() {
        GlobalHotKeys.shared.isPaused = true
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode != 53 { shortcut = Self.shortcut(from: event) }
            stop()
            return nil
        }
    }

    private func stop() {
        guard let eventMonitor else { return }
        NSEvent.removeMonitor(eventMonitor)
        self.eventMonitor = nil
        GlobalHotKeys.shared.isPaused = false
    }

    private static func shortcut(from event: NSEvent) -> KeyShortcut {
        let modifiers = event.modifierFlags
        var flags: CGEventFlags = []
        var label = ""
        if modifiers.contains(.function) { flags.insert(.maskSecondaryFn) }
        if modifiers.contains(.numericPad) { flags.insert(.maskNumericPad) }
        if modifiers.contains(.control) { flags.insert(.maskControl); label += "⌃" }
        if modifiers.contains(.option) { flags.insert(.maskAlternate); label += "⌥" }
        if modifiers.contains(.shift) { flags.insert(.maskShift); label += "⇧" }
        if modifiers.contains(.command) { flags.insert(.maskCommand); label += "⌘" }
        return KeyShortcut(
            keyCode: event.keyCode, flags: flags.rawValue, label: label + name(of: event))
    }

    private static func name(of event: NSEvent) -> String {
        let special: [UInt16: String] = [
            36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 117: "⌦",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
            98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        ]
        return special[event.keyCode] ?? (event.charactersIgnoringModifiers ?? "?").uppercased()
    }
}
