import AppKit

/// Ein Kurzzeitwecker. Die Restzeit steht in der Menüleiste, ein Klick darauf bricht ab.
@MainActor
final class CountdownTimer: NSObject {
    var onFinish: (() -> Void)?
    private var end: Date?
    private var timer: Timer?
    private var item: NSStatusItem?

    /// Ersetzt einen schon laufenden Timer.
    func start(minutes: Int) {
        end = Date(timeIntervalSinceNow: Double(minutes) * 60)
        refresh()
    }

    /// Auch nach dem Aufwachen aufrufen: Im Ruhezustand laufen Timer nicht weiter.
    func refresh() {
        timer?.invalidate()
        timer = nil
        guard let end else { return }
        let remaining = end.timeIntervalSinceNow
        guard remaining > 0.05 else {
            cancel()
            ring()
            onFinish?()
            return
        }
        // Nur zu jeder vollen Minute aufwachen, damit der Leerlauf nichts kostet.
        let minutes = Int((remaining / 60 - 0.001).rounded(.up))
        show(minutes: max(minutes, 1))
        let next = Timer(
            timeInterval: max(remaining - Double(max(minutes, 1) - 1) * 60, 0.05), repeats: false
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    @objc private func cancel() {
        timer?.invalidate()
        timer = nil
        end = nil
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
    }

    private func show(minutes: Int) {
        if item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            let image = NSImage(systemSymbolName: "timer", accessibilityDescription: String(localized: "Timer"))
            image?.isTemplate = true
            item.button?.image = image
            item.button?.imagePosition = .imageLeading
            let menu = NSMenu()
            menu.addItem(withTitle: String(localized: "Cancel Timer"), action: #selector(cancel), keyEquivalent: "")
                .setUp(target: self, symbol: "xmark.circle")
            item.menu = menu
            self.item = item
        }
        item?.button?.title = " " + Self.text(minutes: minutes)
    }

    private func ring() {
        for index in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 1.2) {
                // Eigene Kopie, sonst unterbricht ein Ton den vorigen.
                (NSSound(named: "Glass")?.copy() as? NSSound)?.play()
            }
        }
    }

    static func text(minutes: Int) -> String {
        let (hours, rest) = (minutes / 60, minutes % 60)
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
