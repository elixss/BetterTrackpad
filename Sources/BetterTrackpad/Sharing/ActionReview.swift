import AppKit

/// Fragt nach, bevor fremde Presets etwas mitbringen, das Schaden anrichten kann: Eine Geste
/// startete es später ohne weitere Rückfrage.
@MainActor
enum ActionReview {
    enum Source { case file, agent }

    /// In Tests ersetzbar.
    static var ask: (_ items: [String], Source) -> Bool = showAlert

    /// `true`, wenn nichts Heikles neu ist oder der Nutzer zustimmt.
    static func approves(_ layout: GridLayout, in data: SettingsData, from source: Source) async -> Bool {
        let known = Set(
            (data.presets.map(\.layout) + Array(data.drafts.values)).flatMap(risks))
        var seen = known
        let new = risks(layout).filter { seen.insert($0).inserted }
        guard !new.isEmpty else { return true }
        // Über die Run Loop statt direkt: Aus einem Block der Haupt-Queue heraus stünde
        // sonst die Gestenerkennung still, solange die Frage offen ist.
        return await withCheckedContinuation { continuation in
            RunLoop.main.perform { MainActor.assumeIsolated { continuation.resume(returning: ask(new, source)) } }
        }
    }

    /// Auch Aktionen, die gerade nicht gelten: Eine Einstellung könnte sie wieder einschalten.
    static func risks(_ layout: GridLayout) -> [String] {
        layout.fields.flatMap { [$0.action] + $0.levels.map(\.action) }.compactMap { action in
            switch action.kind {
            case .runCommand where !action.parameter.isEmpty:
                return String(localized: "Terminal Command") + ": " + action.parameter
            case .openApp where !action.parameter.isEmpty && !InstalledApps.isInUsualPlace(action.parameter):
                return String(localized: "Open App") + ": " + action.parameter
            case .openURL where !isWebsite(action.parameter):
                return String(localized: "Open") + ": " + action.parameter
            default:
                return nil
            }
        }
    }

    private static func isWebsite(_ text: String) -> Bool {
        guard let url = MacroRunner.url(from: text) else { return true }
        return ["http", "https"].contains(url.scheme?.lowercased())
    }

    private static func showAlert(_ items: [String], _ source: Source) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = source == .agent
            ? String(localized: "An agent wants to add actions that can change your Mac")
            : String(localized: "This preset can change your Mac")
        alert.informativeText = String(localized: "Only allow this if you know what it does and trust where it comes from.")
        // Scrollbar, damit auch ein langer Befehl ganz zu lesen ist.
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 420, height: 120)
        if let text = scroll.documentView as? NSTextView {
            text.string = items.joined(separator: "\n\n")
            text.isEditable = false
            text.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        }
        alert.accessoryView = scroll
        // Ablehnen ist die Vorgabe, damit ein blindes Enter nichts erlaubt.
        alert.addButton(withTitle: String(localized: "Don't Allow"))
        alert.addButton(withTitle: String(localized: "Allow")).keyEquivalent = ""
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }
}
