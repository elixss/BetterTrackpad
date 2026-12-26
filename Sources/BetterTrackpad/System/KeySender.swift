import AppKit

/// Simuliert Tasten. Braucht die Berechtigung „Bedienungshilfen“.
enum KeySender {
    enum MediaKey: Int {
        case playPause = 16, next = 17, previous = 18
    }

    static func press(_ keyCode: UInt16, flags: CGEventFlags = []) {
        // Eigene Quelle, damit die noch gehaltene Taste nicht mitgesendet wird.
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Drückt auch die Zusatztasten einzeln, wie auf einer echten Tastatur. Einige
    /// Systemfunktionen (etwa Fn-Kürzel) reagieren nur darauf.
    static func pressLikeKeyboard(_ keyCode: UInt16, flags: CGEventFlags) {
        let modifiers: [(CGEventFlags, UInt16)] = [
            (.maskControl, 59), (.maskAlternate, 58), (.maskShift, 56), (.maskCommand, 55),
            (.maskSecondaryFn, 63),
        ].filter { flags.contains($0.0) }
        let source = CGEventSource(stateID: .hidSystemState)
        func post(_ code: UInt16, down: Bool, flags: CGEventFlags, isModifier: Bool) {
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            if isModifier { event?.type = .flagsChanged }
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
            usleep(8_000)
        }
        var held: CGEventFlags = []
        for (flag, code) in modifiers {
            held.insert(flag)
            post(code, down: true, flags: held, isModifier: true)
        }
        post(keyCode, down: true, flags: flags, isModifier: false)
        post(keyCode, down: false, flags: flags, isModifier: false)
        for (flag, code) in modifiers.reversed() {
            held.remove(flag)
            post(code, down: false, flags: held, isModifier: true)
        }
    }

    static func arrow(right: Bool) {
        press(right ? 124 : 123, flags: [.maskNumericPad, .maskSecondaryFn])
    }

    static func press(_ key: MediaKey) {
        for state in [0xA, 0xB] {
            let event = NSEvent.otherEvent(
                with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                data1: (key.rawValue << 16) | (state << 8), data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
