import ApplicationServices
import AppKit
import GestureCore
import ServiceManagement

/// Finger, Freigaben und Autostart für die Einstellungen und die Einführung.
@MainActor
final class SettingsModel: ObservableObject {
    /// Nur ob ein Finger aufliegt. Die Positionen laufen über `feed`.
    @Published private(set) var isTouching = false
    let feed = TouchFeed()
    @Published private(set) var isTrusted = AXIsProcessTrusted()
    @Published private(set) var hasTrackpad = MultitouchMonitor.shared.hasTrackpad
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published private(set) var loginError: String?

    var onTouches: (([Touch]) -> Void)?
    /// Die Freigabe wurde gerade erteilt.
    var onTrusted: (() -> Void)?
    private var timer: Timer?
    private let windows = NSHashTable<NSWindow>.weakObjects()
    private var observers: [NSObjectProtocol] = []
    private var pressureMonitor: Any?

    var launchesAtLogin: Bool { loginStatus == .enabled }

    /// Läuft nur, solange ein Fenster offen ist.
    func connect(to window: NSWindow) {
        windows.add(window)
        guard timer == nil else { return updateReporting() }
        MultitouchMonitor.shared.onTouches = { [weak self] touches in
            guard let self else { return }
            feed.send(touches)
            if isTouching == touches.isEmpty { isTouching = !touches.isEmpty }
            onTouches?(touches)
        }
        observers = [
            NSApplication.didBecomeActiveNotification, NSApplication.didResignActiveNotification,
            NSWindow.didChangeOcclusionStateNotification,
        ].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.updateReporting() }
            }
        }
        // Damit die Anzeige der Klickstufen auch den zweiten Klick kennt. Die Gesten lernen
        // dabei, bei welchem Gewicht er kommt.
        pressureMonitor = NSEvent.addLocalMonitorForEvents(matching: .pressure) { event in
            MultitouchMonitor.shared.setClickStage(event.stage, isOwned: false)
            return event
        }
        updateReporting()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    func disconnect(from window: NSWindow) {
        windows.remove(window)
        MultitouchMonitor.shared.setSuspendsGestures(false, for: .tester)
        MultitouchMonitor.shared.setSuspendsGestures(false, for: .mouse)
        guard windows.allObjects.isEmpty else { return updateReporting() }
        timer?.invalidate()
        timer = nil
        if let pressureMonitor { NSEvent.removeMonitor(pressureMonitor) }
        pressureMonitor = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        MultitouchMonitor.shared.setReportsTouches(false)
        MultitouchMonitor.shared.onTouches = nil
    }

    /// Finger nur zeigen, wenn jemand hinsieht. Ein Fenster im Hintergrund soll nichts kosten.
    private func updateReporting() {
        let isVisible = NSApp.isActive && windows.allObjects.contains { $0.occlusionState.contains(.visible) }
        MultitouchMonitor.shared.setReportsTouches(isVisible)
        guard !isVisible else { return }
        feed.send([])
        if isTouching { isTouching = false }
    }

    func refresh() {
        let trusted = AXIsProcessTrusted()
        if isTrusted != trusted {
            isTrusted = trusted
            if trusted { onTrusted?() }
        }
        let trackpad = MultitouchMonitor.shared.hasTrackpad
        if hasTrackpad != trackpad { hasTrackpad = trackpad }
        // Nur dann kann sich der Status außerhalb der App ändern, während wir warten.
        if loginStatus == .requiresApproval { loginStatus = SMAppService.mainApp.status }
    }

    func setLaunchesAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch {
            loginError = String(localized: "That didn't work. Is the app in your Applications folder?")
        }
        loginStatus = SMAppService.mainApp.status
        if loginStatus == .requiresApproval {
            loginError = String(localized: "Turn on Better Trackpad in System Settings → Login Items.")
        }
    }

    /// Räumt vorher einen veralteten Eintrag weg: Nach einem Update steht die App in den
    /// Systemeinstellungen manchmal noch auf „an“, die Freigabe gilt aber der alten Version
    /// und lässt sich nicht mehr einschalten.
    func requestAccess() {
        guard !AXIsProcessTrusted() else { return refresh() }
        CommandLineTool.run(
            "/usr/bin/tccutil", ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? ""]
        ) { _ in Self.prompt() }
    }

    private static func prompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: pane) { NSWorkspace.shared.open(url) }
    }
}
