import AppKit

/// Meldet, wann die Zusatztasten einer Geste gehalten werden. Solange sie es nicht sind, muss
/// niemand auf das Trackpad hören.
@MainActor
final class KeyGate {
    /// Während einer Passworteingabe und ohne Bedienungshilfen meldet macOS keine Tasten. Ihr
    /// Zustand lässt sich aber immer abfragen.
    private static let fallbackInterval = 0.25
    private static let intervalWithoutAccess = 0.05

    var onChange: ((Bool) -> Void)?
    private(set) var isHeld = false
    private var required: CGEventFlags = []
    private var monitors: [Any] = []
    private var timer: Timer?
    private var hasAccess = false

    var isRunning: Bool { timer != nil }

    func start(_ required: CGEventFlags) {
        self.required = required
        guard timer == nil else { return check() }
        watch()
        check()
    }

    func stop() {
        unwatch()
        isHeld = false
    }

    private func watch() {
        unwatch()
        hasAccess = AXIsProcessTrusted()
        let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            MainActor.assumeIsolated { self?.check() }
            return event
        }
        monitors = [global, local].compactMap { $0 }
        let interval = hasAccess ? Self.fallbackInterval : Self.intervalWithoutAccess
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Nach dem Erteilen gelten die Meldungen erst für neue Beobachter.
                if AXIsProcessTrusted() != self.hasAccess { self.watch() }
                self.check()
            }
        }
        timer.tolerance = interval * 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func unwatch() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        timer?.invalidate()
        timer = nil
    }

    private func check() {
        let held = MultitouchMonitor.areHeld(required)
        guard held != isHeld else { return }
        isHeld = held
        onChange?(held)
    }
}
