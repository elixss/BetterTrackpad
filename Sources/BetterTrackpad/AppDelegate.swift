import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settings = AppSettings()
    private var gestures: GestureController?
    private lazy var presetFolder = PresetFolder(settings: settings)
    private lazy var agentTools = AgentTools(settings: settings)
    private lazy var agentServer = AgentServer(tools: agentTools)
    /// Einzelne Oberflächen für den automatischen Build lassen Dateien und Agenten in Ruhe.
    private var isDemo: Bool { CommandLine.arguments.contains("--demo") }
    private var statusItem: NSStatusItem?
    private let microphones = MicrophoneWatcher()
    private let sound = SoundWatcher()
    private lazy var microphoneIndicator = MuteIndicator(
        symbol: "mic.slash.fill", label: String(localized: "Microphone muted"), color: .systemRed
    ) { [weak self] in self?.microphones.unmuteAll() }
    private lazy var soundIndicator = MuteIndicator(
        symbol: "speaker.slash.fill", label: String(localized: "Sound muted"), color: .systemGray
    ) { VolumeController.isMuted = false }
    /// Raster, Presets und Felder.
    private var editor: NSWindow?
    private let editorState = EditorState()
    private var settingsWindow: NSWindow?
    /// Beide Fenster teilen sich die Finger des Trackpads.
    private var model: SettingsModel?
    private var onboarding: OnboardingController?
    private let updater = Updater()

    /// Vor dem ersten Fenster, sonst verliert es beim Wechsel ins Dock den Fokus wieder.
    func applicationWillFinishLaunching(_ notification: Notification) {
        applyDockVisibility()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = AppLanguage.atLaunch
        let gestures = GestureController(settings: settings)
        self.gestures = gestures
        onboarding = OnboardingController(settings: settings, gestures: gestures) { [weak self] in
            self?.openEditor()
        } learnEditor: { [weak self] in
            self?.showEditorTutorial()
        }
        gestures.onPermissionMissing = { [weak self] in self?.explainPermission() }
        settings.onChange = { [weak self] in
            self?.gestures?.applySettings()
            self?.updateStatusIcon()
            self?.watchMicrophones()
            self?.model?.refresh()
            self?.applyDockVisibility()
            self?.applySharing()
        }
        setUpStatusItem()
        microphones.onChange = { [weak self] in self?.showMuted($0) }
        watchMicrophones()
        sound.onChange = { [weak self] in
            self?.soundIndicator.show($0 ? String(localized: "Sound is muted. Click to unmute.") : nil)
        }
        sound.start()
        startSharing()
        startUpdates()
        setUpMainMenu()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)

        if let index = CommandLine.arguments.firstIndex(of: "--demo") {
            Demo.run(
                CommandLine.arguments.dropFirst(index + 1).first ?? "",
                openEditor: openEditor, openSettings: openSettings, showOnboarding: showOnboarding)
        } else if !OnboardingController.isCompleted {
            showOnboarding(from: .welcome)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        gestures?.shutDown()
        if !isDemo { agentServer.stop() }
    }

    /// Doppelklick auf die App, während sie schon läuft.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showCurrentWindow()
        return false
    }

    /// Doppelklick auf eine Preset-Datei.
    func application(_ application: NSApplication, open urls: [URL]) {
        Task {
            await PresetSharing.importFiles(urls.filter(\.isFileURL), into: settings)
            openEditor()
        }
    }

    // MARK: - Dateien und Agenten

    private func startSharing() {
        guard !isDemo else { return }
        let notify: (String) -> Void = { [weak self] name in
            self?.gestures?.notify(
                symbol: "sparkles", text: String(localized: "An agent changed “\(name)”"))
        }
        presetFolder.onChange = notify
        agentTools.onChange = notify
        presetFolder.start()
        applySharing()
    }

    private func applySharing() {
        guard !isDemo else { return }
        presetFolder.syncSoon()
        agentServer.setEnabled(settings.data.agentAccess)
    }

    // MARK: - Updates

    private func startUpdates() {
        guard !isDemo else { return }
        updater.onFound = { [weak self] version in
            self?.gestures?.notify(
                symbol: "arrow.down.circle.fill", text: String(localized: "Version \(version) is available"))
        }
        updater.start()
    }

    @objc private func checkForUpdates() { updater.check() }

    private func addUpdateItem(to menu: NSMenu) {
        guard updater.isSupported else { return }
        let title = updater.available.map { String(localized: "Update to \($0)…") }
            ?? String(localized: "Check for Updates…")
        menu.addItem(withTitle: title, action: #selector(checkForUpdates), keyEquivalent: "")
            .setUp(target: self, symbol: "arrow.down.circle")
    }

    @objc private func didWake() {
        // Das Trackpad meldet sich erst kurz nach dem Aufwachen zurück.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
            gestures?.restartAfterWake()
        }
    }

    // MARK: - Dock

    private func applyDockVisibility() {
        let policy: NSApplication.ActivationPolicy = settings.data.showsInDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        // Beim Wechsel verliert die App den Fokus, und offene Fenster rutschen nach hinten.
        DispatchQueue.main.async { [self] in
            if let onboarding, onboarding.isOpen {
                onboarding.bringToFront()
            } else {
                // Das vorderste zuletzt, damit es vorn bleibt.
                [editor, settingsWindow].compactMap { $0 }
                    .sorted { !$0.isKeyWindow && $1.isKeyWindow }
                    .forEach { $0.focus() }
            }
        }
    }

    // MARK: - Menüleiste

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(statusItemClicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
        updateStatusIcon()
    }

    private func updateStatusIcon() {
        let image = NSImage(
            systemSymbolName: "rectangle.and.hand.point.up.left.filled",
            accessibilityDescription: "Better Trackpad")
        image?.isTemplate = true
        statusItem?.button?.image = image
        statusItem?.button?.appearsDisabled = !settings.data.isEnabled
    }

    private func watchMicrophones() {
        microphones.watch(macros: settings.data.activeActions)
    }

    private func showMuted(_ muted: [Microphone]) {
        let names = muted.map(\.name).joined(separator: ", ")
        microphoneIndicator.show(muted.isEmpty ? nil : String(localized: "Muted: \(names). Click to unmute."))
    }

    @objc private func statusItemClicked() {
        guard NSApp.currentEvent?.type == .rightMouseUp, let button = statusItem?.button else {
            return showCurrentWindow()
        }
        let menu = NSMenu()
        let toggle = menu.addItem(
            withTitle: String(localized: "Enabled"), action: #selector(toggleEnabled), keyEquivalent: "")
        toggle.target = self
        toggle.state = settings.data.isEnabled ? .on : .off
        let presets = NSMenu()
        func addPresets(_ items: [GridPreset], title: String) {
            guard !items.isEmpty else { return }
            presets.addItem(.sectionHeader(title: title))
            for preset in items {
                let item = presets.addItem(withTitle: preset.name, action: #selector(choosePreset), keyEquivalent: "")
                item.target = self
                item.representedObject = preset.id
                item.badge = settings.data.presetShortcuts[preset.id].map { NSMenuItemBadge(string: $0.localizedLabel) }
                item.state = preset.id == settings.data.preset.id ? .on : .off
            }
        }
        addPresets(settings.data.presets, title: String(localized: "My Presets"))
        for group in GridPreset.groups {
            addPresets(group.presets, title: group.id.title)
        }
        menu.addItem(withTitle: String(localized: "Preset"), action: nil, keyEquivalent: "").submenu = presets
        menu.addItem(withTitle: String(localized: "Edit Fields…"), action: #selector(openEditor), keyEquivalent: "")
            .setUp(target: self, symbol: "rectangle.split.3x3")
        menu.addItem(withTitle: String(localized: "Settings…"), action: #selector(openSettings), keyEquivalent: "")
            .setUp(target: self, symbol: "gearshape")
        menu.addItem(withTitle: String(localized: "Tutorial"), action: nil, keyEquivalent: "").submenu = tutorials
        menu.addItem(withTitle: String(localized: "About Better Trackpad"), action: #selector(showAbout), keyEquivalent: "")
            .setUp(target: self, symbol: "info.circle")
        addUpdateItem(to: menu)
        menu.addItem(.separator())
        menu.addItem(
            withTitle: String(localized: "Quit Better Trackpad"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            .setUp(target: nil, symbol: "power")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
    }

    private var tutorials: NSMenu {
        let menu = NSMenu()
        menu.addItem(
            withTitle: String(localized: "Learn the Editor"), action: #selector(showEditorTutorial), keyEquivalent: "")
            .setUp(target: self, symbol: "rectangle.split.3x3")
        menu.addItem(
            withTitle: String(localized: "Learn the Gestures"), action: #selector(showTutorial), keyEquivalent: "")
            .setUp(target: self, symbol: "hand.point.up.left")
        return menu
    }

    @objc private func toggleEnabled() {
        settings.data.isEnabled.toggle()
    }

    @objc private func choosePreset(_ item: NSMenuItem) {
        if let id = item.representedObject as? String { settings.data.presetID = id }
    }

    /// Ohne Menü funktionieren ⌘C, ⌘V und ⌘W in den Textfeldern nicht.
    private func setUpMainMenu() {
        let main = NSMenu()
        let app = NSMenu()
        app.addItem(
            withTitle: String(localized: "About Better Trackpad"),
            action: #selector(showAbout), keyEquivalent: "").setUp(target: self, symbol: "info.circle")
        addUpdateItem(to: app)
        app.addItem(.separator())
        app.addItem(
            withTitle: String(localized: "Settings…"), action: #selector(openSettings),
            keyEquivalent: ",").setUp(target: self, symbol: "gearshape")
        app.addItem(
            withTitle: String(localized: "Edit Fields…"), action: #selector(openEditor),
            keyEquivalent: "e").setUp(target: self, symbol: "rectangle.split.3x3")
        app.addItem(withTitle: String(localized: "Tutorial"), action: nil, keyEquivalent: "").submenu = tutorials
        app.addItem(.separator())
        app.addItem(
            withTitle: String(localized: "Hide Better Trackpad"),
            action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(
            withTitle: String(localized: "Close Window"), action: #selector(NSWindow.performClose(_:)),
            keyEquivalent: "w")
        app.addItem(
            withTitle: String(localized: "Quit Better Trackpad"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        for submenu in [app, edit] {
            let item = NSMenuItem()
            item.submenu = submenu
            main.addItem(item)
        }
        NSApp.mainMenu = main
    }

    // MARK: - Über

    /// Name, Version und Copyright nimmt macOS aus der Info.plist.
    @objc private func showAbout() {
        // Ohne Dock-Symbol bliebe das Fenster sonst hinter den anderen.
        NSApp.activate(ignoringOtherApps: true)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: Self.credits, .applicationVersion: version + " " + String(localized: "Beta"),
        ])
    }

    private static var credits: NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = 6
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor, .paragraphStyle: style,
        ]
        let text = NSMutableAttributedString()
        func link(_ title: String, _ url: String) {
            var attributes = base
            attributes[.link] = URL(string: url)
            text.append(NSAttributedString(string: title, attributes: attributes))
        }
        func plain(_ string: String) { text.append(NSAttributedString(string: string, attributes: base)) }
        plain(String(localized: "Free software under the GNU GPL 3.0, without any warranty") + "\n")
        link("GitHub", "https://github.com/elixss/BetterTrackpad")
        plain("\n" + String(localized: "Includes Sparkle by the Sparkle Project (MIT)"))
        plain("\n" + String(localized: "Includes mediaremote-adapter by Jonas van den Berg and contributors (BSD 3-Clause)"))
        return text
    }

    // MARK: - Fenster

    @objc private func openEditor() {
        onboarding?.close()
        if editor == nil {
            let model = sharedModel
            editor = .glass(
                size: EditorView.size,
                content: EditorWindow(
                    settings: settings, model: model, state: editorState, updater: updater,
                    openSettings: { [weak self] in self?.openSettings() },
                    practiceGestures: { [weak self] in self?.showTutorial() },
                    test: { [weak self] in self?.gestures?.test($0) }),
                delegate: self)
            if let editor { model.connect(to: editor) }
        }
        editor?.focus()
    }

    @objc private func openSettings() {
        onboarding?.close()
        if settingsWindow == nil {
            let model = sharedModel
            settingsWindow = .glass(
                size: SettingsView.size, title: String(localized: "Settings"),
                content: SettingsView(settings: settings, model: model, updater: updater), delegate: self)
            if let settingsWindow { model.connect(to: settingsWindow) }
        }
        settingsWindow?.focus()
    }

    private var sharedModel: SettingsModel {
        if let model { return model }
        let new = SettingsModel()
        // Nach der Freigabe liegt das Fenster hinter den Systemeinstellungen.
        new.onTrusted = { [weak self] in self?.editor?.focus() }
        model = new
        return new
    }

    /// Beim ersten Mal ausführlich, danach reicht der kurze Hinweis.
    private func explainPermission() {
        let key = "permissionExplained"
        guard !isDemo, !UserDefaults.standard.bool(forKey: key), editorState.tutorial == nil else { return }
        UserDefaults.standard.set(true, forKey: key)
        openEditor()
        editorState.showsAccessInfo = true
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        model?.disconnect(from: closing)
        if closing === editor {
            editor = nil
            editorState.endTutorial()
            editorState.showsAccessInfo = false
        } else { settingsWindow = nil }
        if editor == nil, settingsWindow == nil { model = nil }
        // Erst nach dem Schließen freigeben, dann ist der Speicher wieder leer.
        DispatchQueue.main.async { closing.contentView = nil }
    }

    // MARK: - Einführung

    /// Die übrigen Fenster schließen: Die Einführung bekommt die Finger des Trackpads allein.
    private func showOnboarding(from step: OnboardingModel.Step) {
        editor?.close()
        settingsWindow?.close()
        onboarding?.show(from: step)
    }

    @objc private func showEditorTutorial() {
        openEditor()
        editorState.startTutorial(settings.data)
    }

    @objc private func showTutorial() {
        showOnboarding(from: .mode)
    }

    /// Klick auf das Symbol: Eine laufende Einführung geht vor.
    private func showCurrentWindow() {
        if let onboarding, onboarding.isOpen { onboarding.bringToFront() } else { openEditor() }
    }
}

extension NSMenuItem {
    /// Seit macOS 26 tragen Menüeinträge für häufige Aktionen ein Symbol.
    func setUp(target: AnyObject?, symbol: String) {
        self.target = target
        if #available(macOS 26.0, *) {
            image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
    }
}
