import AppKit

@main
@MainActor
enum BetterTrackpadApp {
    // `NSApplication` hält seinen Delegate nur schwach.
    private static let delegate = AppDelegate()

    static func main() {
        // Von einem Agenten gestartet: nur weiterreichen, keine zweite App öffnen.
        if CommandLine.arguments.contains(AgentRelay.argument) { AgentRelay.run() }
        let app = NSApplication.shared
        app.delegate = delegate
        // Ob die App im Dock steht, entscheidet danach die Einstellung.
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
