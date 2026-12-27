import AppKit

/// Das einzige Recht, das die App nutzt. Es ist freiwillig: Ohne laufen alle Aktionen, die
/// weder Tasten drücken noch fremde Fenster verschieben.
@MainActor
enum AccessPermission {
    static let sourceCode = URL(string: "https://github.com/elixss/BetterTrackpad")!

    /// Seit 27.3 fragt macOS nicht mehr selbst, sondern nur noch bei Apps mit einer Berechtigung
    /// für Bedienungshilfen. Alle anderen fügt man in den Systemeinstellungen von Hand hinzu und
    /// bestätigt dort fünf rote Warnungen.
    static let isAddedByHand = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))

    static var isGranted: Bool { AXIsProcessTrusted() }

    /// Wie die Seite in den Systemeinstellungen heißt.
    static var name: String {
        isAddedByHand
            ? String(localized: "System & App Protection Override") : String(localized: "Accessibility")
    }

    static func request() {
        guard !isAddedByHand else {
            // Damit steht die App hinter dem + unter „Zuletzt angefordert“.
            prompt()
            return openSettings()
        }
        // Räumt vorher einen veralteten Eintrag weg: Nach einem Update steht die App in den
        // Systemeinstellungen manchmal noch auf „an“, die Freigabe gilt aber der alten Version
        // und lässt sich nicht mehr einschalten.
        CommandLineTool.run(
            "/usr/bin/tccutil", ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? ""]
        ) { _ in prompt() }
    }

    private static func prompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private static func openSettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}

extension MacroKind {
    /// Drückt Tasten oder steuert andere Apps.
    var needsPermission: Bool {
        switch self {
        case .pastePlain, .windowLeft, .windowRight, .windowFill, .windowCenter, .notifications, .keyShortcut:
            return true
        default:
            return keyCombo != nil
        }
    }
}
