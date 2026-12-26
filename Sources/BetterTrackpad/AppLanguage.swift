import AppKit

/// Sprache der App. Nutzt dieselbe Einstellung wie macOS unter „Sprache & Region“ →
/// „Apps“, beide bleiben also gleich.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, german = "de", english = "en", french = "fr", spanish = "es", italian = "it"
    case chinese = "zh-Hans"

    private static let key = "AppleLanguages"
    /// macOS liest die Sprache nur beim Start.
    static let atLaunch = current

    var id: String { rawValue }

    /// In der eigenen Sprache, damit man sie immer wiederfindet.
    var title: String {
        switch self {
        case .system: return String(localized: "Same as System")
        case .german: return "Deutsch"
        case .english: return "English"
        case .french: return "Français"
        case .spanish: return "Español"
        case .italian: return "Italiano"
        case .chinese: return "简体中文"
        }
    }

    static var current: AppLanguage {
        // `standard` allein lieferte auch die Liste des Systems.
        let own = Bundle.main.bundleIdentifier
            .flatMap(UserDefaults.standard.persistentDomain)?[key] as? [String]
        guard let code = own?.first else { return .system }
        // macOS hängt oft die Region an, etwa „de-DE“ oder „zh-Hans-CN“.
        return allCases.first { $0 != .system && code.hasPrefix($0.rawValue) } ?? .system
    }

    func select() {
        if self == .system {
            UserDefaults.standard.removeObject(forKey: Self.key)
        } else {
            UserDefaults.standard.set([rawValue], forKey: Self.key)
        }
    }

    @MainActor static func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(
            at: Bundle.main.bundleURL, configuration: configuration
        ) { _, error in
            guard error == nil else { return }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}
