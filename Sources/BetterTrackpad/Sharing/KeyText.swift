import CoreGraphics

/// Tastenkürzel als Text, etwa `cmd+shift+k`.
@MainActor
enum KeyText {
    private static let modifiers: [(name: String, symbol: String, flag: CGEventFlags)] = [
        ("ctrl", "⌃", .maskControl), ("alt", "⌥", .maskAlternate),
        ("shift", "⇧", .maskShift), ("cmd", "⌘", .maskCommand), ("fn", "", .maskSecondaryFn),
    ]
    private static let aliases = [
        "command": "cmd", "option": "alt", "opt": "alt", "control": "ctrl", "enter": "return", "esc": "escape",
    ]
    private static let keys: [(name: String, code: UInt16, label: String)] = [
        ("return", 36, "↩"), ("tab", 48, "⇥"), ("space", 49, "Space"), ("backspace", 51, "⌫"),
        ("delete", 117, "⌦"), ("escape", 53, "⎋"), ("left", 123, "←"), ("right", 124, "→"),
        ("down", 125, "↓"), ("up", 126, "↑"), ("home", 115, "↖"), ("end", 119, "↘"),
        ("pageup", 116, "⇞"), ("pagedown", 121, "⇟"), ("plus", 0, "+"),
        ("f1", 122, "F1"), ("f2", 120, "F2"), ("f3", 99, "F3"), ("f4", 118, "F4"), ("f5", 96, "F5"),
        ("f6", 97, "F6"), ("f7", 98, "F7"), ("f8", 100, "F8"), ("f9", 101, "F9"), ("f10", 109, "F10"),
        ("f11", 103, "F11"), ("f12", 111, "F12"),
    ]
    /// Diese Tasten melden macOS-Programmen zusätzliche Angaben, ohne die sie nicht reagieren.
    private static let arrows: Set<UInt16> = [123, 124, 125, 126]

    static func shortcut(_ text: String) throws -> KeyShortcut {
        func fail(_ reason: String) -> PresetDocument.Problem {
            .init("the keyboard shortcut “\(text)” \(reason). Use a form like “cmd+shift+k”.")
        }
        let parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }.map { aliases[$0] ?? $0 }
        guard let name = parts.last, !name.isEmpty else { throw fail("has no key") }
        var flags: CGEventFlags = []
        for part in parts.dropLast() {
            guard let modifier = modifiers.first(where: { $0.name == part }) else {
                throw fail("has an unknown modifier “\(part)”")
            }
            flags.insert(modifier.flag)
        }
        let symbols = modifiers.filter { flags.contains($0.flag) }.map(\.symbol).joined()
        if name.hasPrefix("code:"), let code = UInt16(name.dropFirst(5)), code < 128 {
            return KeyShortcut(keyCode: code, flags: flags.rawValue, label: symbols + "#\(code)")
        }
        if let key = keys.first(where: { $0.name == name }), key.name != "plus" {
            if arrows.contains(key.code) { flags.formUnion([.maskSecondaryFn, .maskNumericPad]) }
            return KeyShortcut(keyCode: key.code, flags: flags.rawValue, label: symbols + key.label)
        }
        let character = name == "plus" ? "+" : name
        guard character.count == 1, let code = KeyLayout.keyCode(for: Character(character)) else {
            throw fail("has an unknown key “\(name)”")
        }
        return KeyShortcut(keyCode: code, flags: flags.rawValue, label: symbols + character.uppercased())
    }

    static func text(_ shortcut: KeyShortcut) -> String {
        let flags = CGEventFlags(rawValue: shortcut.flags)
        let names = modifiers.filter {
            flags.contains($0.flag) && !($0.flag == .maskSecondaryFn && arrows.contains(shortcut.keyCode))
        }.map(\.name)
        let label = shortcut.label.drop { "⌃⌥⇧⌘".contains($0) }.lowercased()
        let key = keys.first { $0.code == shortcut.keyCode && $0.name != "plus" }?.name ?? (label == "+" ? "plus" : label)
        let text = (names + [key]).joined(separator: "+")
        // Was sich nicht eindeutig zurücklesen lässt, steht mit seiner Nummer da.
        let back = try? self.shortcut(text)
        return back?.keyCode == shortcut.keyCode && back?.flags == shortcut.flags
            ? text : (names + ["code:\(shortcut.keyCode)"]).joined(separator: "+")
    }
}
