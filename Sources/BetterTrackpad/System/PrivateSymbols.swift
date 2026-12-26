import Foundation

/// Lädt Funktionen aus Systembibliotheken zur Laufzeit. Fehlt eine nach einem
/// macOS-Update, fällt nur die betroffene Funktion aus, nicht die ganze App.
struct DynamicLibrary {
    private let handle: UnsafeMutableRawPointer?

    init(_ path: String) {
        handle = dlopen(path, RTLD_LAZY)
    }

    func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }
}
