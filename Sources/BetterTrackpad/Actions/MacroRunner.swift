import AppKit
import IOKit.pwr_mgt

/// Führt die Aktionen aus. Gibt einen kurzen Hinweis zurück,
/// wenn das Ergebnis sonst nicht sichtbar wäre.
@MainActor
final class MacroRunner {
    struct Notice {
        var symbol: String
        var text: String
    }

    private typealias DockNotify = @convention(c) (CFString, Int32) -> Void
    private typealias Action = @convention(c) () -> Void
    private typealias GetTheme = @convention(c) () -> Bool
    private typealias SetTheme = @convention(c) (Bool) -> Void

    /// Für Ergebnisse, die erst nach kurzer Zeit feststehen.
    var onNotice: ((Notice) -> Void)?
    /// Eine Aktion lief nicht, weil das Recht fehlt.
    var onPermissionMissing: (() -> Void)?
    private var awakeAssertion: IOPMAssertionID?

    func run(_ action: MacroAction) -> Notice? {
        if let combo = action.kind.keyCombo { return press(combo, for: action.kind) }
        switch action.kind {
        case .playPause: return media(.playPause)
        case .nextTrack: return media(.next)
        case .previousTrack: return media(.previous)
        case .mute:
            VolumeController.isMuted.toggle()
            return VolumeController.isMuted
                ? Notice(symbol: "speaker.slash.fill", text: String(localized: "Sound off"))
                : Notice(symbol: "speaker.wave.2.fill", text: String(localized: "Sound on"))
        case .muteMicrophone:
            return toggleMicrophone(action)

        case .pastePlain: return pastePlain()

        case .windowLeft: return tile(.leftHalf)
        case .windowRight: return tile(.rightHalf)
        case .windowFill: return tile(.fill)
        case .windowCenter: return tile(.center)
        case .showDesktop: dock("com.apple.showdesktop.awake")
        case .missionControl: dock("com.apple.expose.awake")
        case .appWindows: dock("com.apple.expose.front.awake")
        case .launchpad:
            // Ab macOS 26 ersetzt „Apps“ das Launchpad.
            let apps = ["/System/Applications/Apps.app", "/System/Applications/Launchpad.app"]
            if let path = apps.first(where: { FileManager.default.fileExists(atPath: $0) }) { return open(path) }

        case .notifications: return openNotificationCenter()
        case .darkMode: toggleDarkMode()
        case .keepAwake: return toggleKeepAwake()
        case .lockScreen:
            let login = DynamicLibrary("/System/Library/PrivateFrameworks/login.framework/login")
            guard let lock = login.symbol("SACLockScreenImmediate", as: Action.self) else {
                return keys(12, [.maskCommand, .maskControl])
            }
            lock()
        case .forceQuit: return open("/System/Applications/Utilities/Activity Monitor.app")
        case .displaySleep: launch("/usr/bin/pmset", ["displaysleepnow"])

        case .quickNote:
            // Fn-Q holt ab Werk die letzte Schnellnotiz zurück. Diese Adresse legt immer eine neue an.
            if let url = URL(string: "applenotes://newNote?displayMode=paper"), !NSWorkspace.shared.open(url) {
                return open("/System/Applications/Notes.app")
            }
        case .downloads:
            if let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                NSWorkspace.shared.open(folder)
            }
        case .openApp:
            return action.parameter.isEmpty ? incomplete : open(action.parameter)
        case .openURL:
            guard let url = Self.url(from: action.parameter) else { return incomplete }
            NSWorkspace.shared.open(url)
        case .keyShortcut:
            guard let shortcut = action.shortcut else { return incomplete }
            return keys(shortcut.keyCode, CGEventFlags(rawValue: shortcut.flags))
        case .runShortcut:
            guard !action.parameter.isEmpty else { return incomplete }
            let name = action.parameter
            SiriShortcuts.run(name) { [weak self] in
                self?.onNotice?(Notice(
                    symbol: "exclamationmark.triangle.fill",
                    text: String(localized: "The shortcut “\(name)” failed")))
            }
        case .runCommand:
            guard !action.parameter.isEmpty else { return incomplete }
            launch("/bin/zsh", ["-lc", action.parameter])

        default:
            break // Alle übrigen laufen über Tasten, siehe oben.
        }
        return nil
    }

    static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed.contains("://") ? trimmed : "https://" + trimmed)
    }

    private var incomplete: Notice {
        Notice(symbol: "exclamationmark.triangle.fill", text: String(localized: "Not set up yet"))
    }

    private var permissionMissing: Notice? {
        guard !AccessPermission.isGranted else { return nil }
        onPermissionMissing?()
        return Notice(symbol: "hand.raised.fill", text: String(localized: "This action needs a permission"))
    }

    private func media(_ key: KeySender.MediaKey) -> Notice? {
        // Der Adapter braucht kein Recht, erreicht aber nur, was schon spielt.
        guard AccessPermission.isGranted else {
            MediaController.send(key) { [weak self] in
                self?.onNotice?(Notice(symbol: "play.slash.fill", text: String(localized: "Nothing is playing")))
            }
            return nil
        }
        KeySender.press(key)
        return nil
    }

    private func keys(_ code: UInt16, _ flags: CGEventFlags) -> Notice? {
        if let permissionMissing { return permissionMissing }
        KeySender.press(code, flags: flags)
        return nil
    }

    private func press(_ combo: KeyCombo, for kind: MacroKind) -> Notice? {
        if let permissionMissing { return permissionMissing }
        guard var keys = resolve(combo) else {
            return Notice(symbol: "keyboard", text: String(localized: "Key not found in this keyboard layout"))
        }
        let hotKey = kind.systemHotKey
        let isForSystem = hotKey != nil || combo.flags.contains(.maskSecondaryFn)
        guard isForSystem else {
            KeySender.press(keys.code, flags: keys.flags)
            return nil
        }

        if let hotKey {
            guard let configured = hotKey.keys else { return fallback(for: kind) }
            keys = configured
        }
        // Eine noch gehaltene Taste würde das Systemkürzel verfälschen (⌘ + Fn-C).
        whenModifiersReleased { [self, keys] in
            let wasDisabled = hotKey.map { !$0.isEnabled } ?? false
            if wasDisabled { hotKey?.setEnabled(true) }
            if let view = kind.spotlightView, Self.isSpotlightOpen { return showSpotlight(view) }
            KeySender.pressLikeKeyboard(keys.code, flags: keys.flags)
            if let view = kind.spotlightView { showSpotlight(view) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [self] in
                if wasDisabled { hotKey?.setEnabled(false) }
                guard kind == .screenshotArea || kind == .screenshotTools else { return }
                if !Self.isRunning("screencapture") { _ = fallback(for: kind) }
            }
        }
        return nil
    }

    private func resolve(_ combo: KeyCombo) -> (code: UInt16, flags: CGEventFlags)? {
        switch combo.key {
        case .code(let code):
            return (code, combo.flags)
        case .character(let character):
            if let code = KeyLayout.keyCode(for: character) { return (code, combo.flags) }
            // Auf amerikanischen Tastaturen liegt + mit Umschalttaste auf =.
            if character == "+", let code = KeyLayout.keyCode(for: "=") {
                return (code, combo.flags.union(.maskShift))
            }
            return nil
        }
    }

    /// Wartet höchstens zwei Sekunden auf das Loslassen.
    private func whenModifiersReleased(tries: Int = 100, _ action: @escaping @MainActor () -> Void) {
        let held = CGEventSource.flagsState(.hidSystemState)
            .intersection([.maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn])
        if held.isEmpty || tries == 0 { return action() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [self] in
            whenModifiersReleased(tries: tries - 1, action)
        }
    }

    /// Ersatz ohne Tastenkürzel.
    private func fallback(for kind: MacroKind) -> Notice? {
        switch kind {
        case .screenshotArea, .screenshotCopy, .screenshotFull, .screenshotTools:
            return open("/System/Applications/Utilities/Screenshot.app")
        default:
            return Notice(symbol: "keyboard", text: String(localized: "No keyboard shortcut assigned in macOS"))
        }
    }

    /// Wartet höchstens zwei Sekunden, bis Spotlight offen ist, und wechselt dann den Bereich.
    private func showSpotlight(_ view: Int, tries: Int = 40) {
        guard tries > 0 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [self] in
            guard Self.isSpotlightOpen else { return showSpotlight(view, tries: tries - 1) }
            // Das Fenster ist kurz vor dem Eingabefeld da.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                // Die Tasten 1 bis 4 liegen auf jeder Tastatur an derselben Stelle.
                KeySender.pressLikeKeyboard([18, 19, 20, 21][view - 1], flags: .maskCommand)
            }
        }
    }

    /// Seit macOS 27 gehört das Fenster zu Siri und bleibt auch geschlossen da, nur durchsichtig.
    private static var isSpotlightOpen: Bool {
        ["com.apple.Spotlight", "com.apple.campo"].contains { windowCount(of: $0, minimumAlpha: 0.5) > 0 }
    }

    private static func windowCount(of bundleID: String, minimumAlpha: Double) -> Int {
        guard let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: bundleID).first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID)
                as? [[String: Any]]
        else { return 0 }
        return windows.filter {
            $0[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier
                && $0[kCGWindowAlpha as String] as? Double ?? 1 >= minimumAlpha
        }.count
    }

    private static func isRunning(_ name: String) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        process.arguments = ["-x", name]
        process.standardOutput = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private func toggleMicrophone(_ action: MacroAction) -> Notice? {
        let microphones = Microphone.selected(by: action.parameter)
        guard !microphones.isEmpty else {
            return Notice(symbol: "mic.slash", text: String(localized: "The selected microphone isn't connected"))
        }
        let adjustable = microphones.filter { $0.isMuted != nil }
        let name = microphones.count == 1 ? microphones[0].name : String(localized: "All Microphones")
        guard !adjustable.isEmpty else {
            return Notice(symbol: "mic.slash", text: String(localized: "\(name): can't be muted"))
        }
        // Ist auch nur eins noch an, werden alle ausgeschaltet.
        let mute = adjustable.contains { $0.isMuted == false }
        adjustable.forEach { $0.setMuted(mute) }
        // Das Gerät übernimmt den Wert verzögert. Angezeigt wird, was wirklich gilt.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            // Bei „alle“ zählt auch ein Mikrofon, das sich nicht ausschalten lässt.
            let done = mute
                ? microphones.allSatisfy { $0.isMuted == true }
                : adjustable.allSatisfy { $0.isMuted == false }
            switch (mute, done) {
            case (true, true): onNotice?(Notice(symbol: "mic.slash.fill", text: String(localized: "\(name): off")))
            case (false, true): onNotice?(Notice(symbol: "mic.fill", text: String(localized: "\(name): on")))
            case (true, false):
                onNotice?(Notice(symbol: "exclamationmark.triangle.fill", text: String(localized: "\(name): still on")))
            case (false, false):
                onNotice?(Notice(symbol: "exclamationmark.triangle.fill", text: String(localized: "\(name): still muted")))
            }
        }
        return nil
    }

    /// Klickt auf die Uhr in der Menüleiste; ein Kürzel ist ab Werk nicht zugewiesen.
    private func openNotificationCenter() -> Notice? {
        if let permissionMissing { return permissionMissing }
        let failed = Notice(symbol: "bell.slash", text: String(localized: "Can't open Notification Center"))
        guard let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.controlcenter").first
        else { return failed }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        guard let bar = Self.attribute(element, "AXExtrasMenuBar"),
              CFGetTypeID(bar) == AXUIElementGetTypeID(),
              let items = Self.attribute(bar as! AXUIElement, kAXChildrenAttribute) as? [AXUIElement],
              let clock = items.first(where: {
                  Self.attribute($0, kAXIdentifierAttribute) as? String == "com.apple.menuextra.clock"
              })
        else { return failed }
        return AXUIElementPerformAction(clock, kAXPressAction as CFString) == .success ? nil : failed
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private func pastePlain() -> Notice? {
        let pasteboard = NSPasteboard.general
        guard let text = pasteboard.string(forType: .string) else {
            return Notice(symbol: "doc.on.clipboard", text: String(localized: "No text on the clipboard"))
        }
        if let permissionMissing { return permissionMissing }
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return press(KeyCombo(.character("v"), .maskCommand), for: .paste)
    }

    private func tile(_ position: WindowTiler.Position) -> Notice? {
        if let permissionMissing { return permissionMissing }
        return WindowTiler.move(to: position)
            ? nil : Notice(symbol: "macwindow", text: String(localized: "This window can't be arranged"))
    }

    private func dock(_ name: String) {
        let services = DynamicLibrary(
            "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices")
        services.symbol("CoreDockSendNotification", as: DockNotify.self)?(name as CFString, 0)
    }

    private func open(_ path: String) -> Notice? {
        guard FileManager.default.fileExists(atPath: path) else {
            return Notice(symbol: "questionmark.app", text: String(localized: "App not found"))
        }
        NSWorkspace.shared.openApplication(
            at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
        return nil
    }

    private func launch(_ path: String, _ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
    }

    private func toggleDarkMode() {
        let skyLight = DynamicLibrary("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight")
        guard let get = skyLight.symbol("SLSGetAppearanceThemeLegacy", as: GetTheme.self),
              let set = skyLight.symbol("SLSSetAppearanceThemeLegacy", as: SetTheme.self)
        else { return }
        set(!get())
    }

    private func toggleKeepAwake() -> Notice {
        if let assertion = awakeAssertion {
            IOPMAssertionRelease(assertion)
            awakeAssertion = nil
            return Notice(symbol: "moon.zzz.fill", text: String(localized: "Mac can sleep again"))
        }
        var assertion = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Better Trackpad: Keep Awake" as CFString, &assertion)
        guard result == kIOReturnSuccess else {
            return Notice(symbol: "exclamationmark.triangle.fill", text: String(localized: "Can't keep the Mac awake"))
        }
        awakeAssertion = assertion
        return Notice(symbol: "cup.and.saucer.fill", text: String(localized: "Mac stays awake"))
    }
}
