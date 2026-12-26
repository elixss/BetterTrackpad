import Carbon

/// Findet die Taste zu einem Zeichen im aktuellen Tastaturlayout. Nötig, weil etwa
/// Z auf deutschen Tastaturen woanders liegt als auf amerikanischen.
@MainActor
enum KeyLayout {
    static func keyCode(for character: Character) -> UInt16? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes -> UInt16? in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            // Ab 65 beginnt der Ziffernblock.
            return (UInt16(0)..<65).first { code in
                var deadKeys: UInt32 = 0
                var length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(
                    layout, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                    OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, 4, &length, &characters)
                return status == noErr
                    && String(utf16CodeUnits: characters, count: length) == String(character)
            }
        }
    }
}
