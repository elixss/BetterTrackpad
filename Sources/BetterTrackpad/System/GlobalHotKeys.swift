import Carbon.HIToolbox
import CoreGraphics

/// Tastenkürzel, die in jeder App gelten. Braucht keine Berechtigung, denn macOS meldet
/// nur genau diese Kürzel.
@MainActor
final class GlobalHotKeys {
    static let shared = GlobalHotKeys()

    var onPress: ((String) -> Void)?
    /// Während ein Kürzel aufgenommen wird, soll das alte nichts auslösen.
    var isPaused = false {
        didSet { if isPaused != oldValue { register() } }
    }

    private static let signature: OSType = 0x4254_4B59 // „BTKY“
    private var shortcuts: [String: KeyShortcut] = [:]
    private var registered: [EventHotKeyRef] = []
    /// Der Index ist die Nummer, die macOS beim Drücken meldet.
    private var ids: [String] = []
    private var handler: EventHandlerRef?

    func update(_ shortcuts: [String: KeyShortcut]) {
        guard shortcuts != self.shortcuts else { return }
        self.shortcuts = shortcuts
        register()
    }

    /// Ohne ⌘, ⌥ oder ⌃ fehlte die Taste sonst überall beim Tippen. F-Tasten gehen allein.
    static func isAllowed(_ shortcut: KeyShortcut) -> Bool {
        let flags = CGEventFlags(rawValue: shortcut.flags)
        return !flags.intersection([.maskCommand, .maskAlternate, .maskControl]).isEmpty
            || functionKeys.contains(shortcut.keyCode)
    }

    /// Ob macOS das Kürzel noch vergibt. Vorher muss `isPaused` gesetzt sein.
    static func isFree(_ shortcut: KeyShortcut) -> Bool {
        guard let test = register(shortcut, number: 999) else { return false }
        UnregisterEventHotKey(test)
        return true
    }

    private static let functionKeys: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]

    private func register() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
        ids = []
        guard !isPaused, !shortcuts.isEmpty else { return }
        installHandler()
        for (id, shortcut) in shortcuts {
            guard let key = Self.register(shortcut, number: UInt32(ids.count)) else { continue }
            registered.append(key)
            ids.append(id)
        }
    }

    private static func register(_ shortcut: KeyShortcut, number: UInt32) -> EventHotKeyRef? {
        let flags = CGEventFlags(rawValue: shortcut.flags)
        let pairs: [(CGEventFlags, Int)] = [
            (.maskCommand, cmdKey), (.maskAlternate, optionKey),
            (.maskControl, controlKey), (.maskShift, shiftKey),
        ]
        let modifiers = pairs.filter { flags.contains($0.0) }.reduce(0) { $0 | $1.1 }
        var key: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode), UInt32(modifiers), EventHotKeyID(signature: signature, id: number),
            GetEventDispatcherTarget(), 0, &key)
        return status == noErr ? key : nil
    }

    private func installHandler() {
        guard handler == nil else { return }
        var type = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard id.signature == GlobalHotKeys.signature else { return OSStatus(eventNotHandledErr) }
            let number = Int(id.id)
            MainActor.assumeIsolated { GlobalHotKeys.shared.pressed(number) }
            return noErr
        }, 1, &type, nil, &handler)
    }

    private func pressed(_ number: Int) {
        if ids.indices.contains(number) { onPress?(ids[number]) }
    }
}
