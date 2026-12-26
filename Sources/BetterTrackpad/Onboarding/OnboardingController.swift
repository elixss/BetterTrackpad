import AppKit
import SwiftUI

/// Das Fenster der Einführung. Erscheint beim ersten Start und jederzeit auf Wunsch.
@MainActor
final class OnboardingController: NSObject, NSWindowDelegate {
    private static let completedKey = "onboardingCompleted"
    static var isCompleted: Bool { UserDefaults.standard.bool(forKey: completedKey) }

    private let settings: AppSettings
    private let gestures: GestureController
    private let openEditor: () -> Void
    private let learnEditor: () -> Void
    private var window: NSWindow?
    private var model: OnboardingModel?
    private var system: SettingsModel?
    private var keyMonitor: Any?

    init(
        settings: AppSettings, gestures: GestureController, openEditor: @escaping () -> Void,
        learnEditor: @escaping () -> Void
    ) {
        self.settings = settings
        self.gestures = gestures
        self.openEditor = openEditor
        self.learnEditor = learnEditor
    }

    var isOpen: Bool { window != nil }

    func show(from step: OnboardingModel.Step) {
        close()
        let model = OnboardingModel(settings: settings, firstStep: step)
        let system = SettingsModel()
        model.onPractice = { [weak self, weak model, weak system] isOn in
            self?.gestures.practice(isOn ? { model?.handle($0) } : nil)
            system?.refresh()
        }
        system.onTouches = { [weak model] in model?.touchesChanged($0) }
        // Nach der Freigabe liegt das Fenster hinter den Systemeinstellungen.
        system.onTrusted = { [weak self] in self?.bringToFront() }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak model] event in
            model?.refreshKeys()
            return event
        }
        self.model = model
        self.system = system
        window = .glass(
            size: OnboardingView.size, minimizable: false,
            content: OnboardingView(
                settings: settings, model: model, system: system,
                finish: { [weak self] in self?.close() },
                openEditor: openEditor, learnEditor: learnEditor),
            delegate: self)
        if let window { system.connect(to: window) }
        bringToFront()
        if step == .tutorial { model.go(to: .tutorial) }
    }

    func bringToFront() {
        window?.focus()
    }

    func close() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        // Auch wer abbricht, soll nicht bei jedem Start gefragt werden.
        UserDefaults.standard.set(true, forKey: Self.completedKey)
        if model?.isPracticing == true { gestures.practice(nil) }
        if let window { system?.disconnect(from: window) }
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        model = nil
        system = nil
        // Erst nach dem Schließen freigeben, dann ist der Speicher wieder leer.
        let closing = window
        window = nil
        DispatchQueue.main.async { closing?.contentView = nil }
    }
}
