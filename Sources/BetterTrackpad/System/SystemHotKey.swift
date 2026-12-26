import CoreGraphics

/// Tastenkürzel, die macOS selbst belegt. Fragt die tatsächlich eingestellte
/// Kombination ab, denn sie lässt sich in den Systemeinstellungen ändern oder abschalten.
enum SystemHotKey: Int32 {
    case screenshotFull = 28
    case screenshotArea = 30
    case screenshotCopy = 31
    case spotlight = 64
    case previousSpace = 79
    case nextSpace = 81
    case screenshotTools = 184
    case quickNote = 190

    private typealias GetValue = @convention(c) (
        Int32, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt32>
    ) -> Int32
    private typealias IsEnabled = @convention(c) (Int32) -> Bool
    private typealias SetEnabled = @convention(c) (Int32, Bool) -> Int32

    private static let library = DynamicLibrary(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight")

    /// `nil`, wenn keine Taste zugewiesen ist.
    var keys: (code: UInt16, flags: CGEventFlags)? {
        guard let get = Self.library.symbol("SLSGetSymbolicHotKeyValue", as: GetValue.self) else { return nil }
        var character: UInt16 = 0
        var code: UInt16 = 0
        var modifiers: UInt32 = 0
        guard get(rawValue, &character, &code, &modifiers) == 0, code != .max else { return nil }
        return (code, CGEventFlags(rawValue: UInt64(modifiers)))
    }

    var isEnabled: Bool {
        Self.library.symbol("SLSIsSymbolicHotKeyEnabled", as: IsEnabled.self)?(rawValue) ?? true
    }

    func setEnabled(_ enabled: Bool) {
        _ = Self.library.symbol("SLSSetSymbolicHotKeyEnabled", as: SetEnabled.self)?(rawValue, enabled)
    }
}
