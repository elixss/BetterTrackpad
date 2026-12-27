import AppKit
import GestureCore

/// Verbindet erkannte Gesten mit Lautstärke, Helligkeit, Medien und Aktionen.
@MainActor
final class GestureController {
    private let settings: AppSettings
    private let hud = HUDController()
    private let chooser = PresetChooser()
    private let runner = MacroRunner()
    private let pointer = PointerGuard()
    private let shield = ClickShield()
    private let monitor = MultitouchMonitor.shared

    private let volumeWriter = ValueWriter { VolumeController.volume = $0 }
    private let brightnessWriter = ValueWriter { BrightnessController.brightness = $0 }

    private let countdown = CountdownTimer()

    private var watchdog: Timer?
    /// Zählt die Gesten, damit eine alte Aktion nicht die Sperre einer neuen Geste löst.
    private var gestureCount = 0
    /// Eigene Zählung: Ein erwarteter Klick ist noch keine Geste und darf nicht verhindern, dass
    /// die vorige den Zeiger freigibt.
    private var expectedClicks = 0
    private var failsafe: Timer?
    private var idleSince: Date?
    private var level: Double?
    private var detents = DetentTracker(value: 0)
    private var lastTravel = 0.0
    private var media: MediaSession?
    private var mediaCounter = 0
    private var timerHours = 0
    /// Wie fest gerade auf die Aktion gedrückt wird, 0 ist die einfache.
    private var pressLevel = 0
    /// Bekommt im Tutorial jedes Ereignis. Solange gesetzt, laufen Einblendungen und Klicks
    /// wie gewohnt, aber am Mac ändert sich nichts.
    private var onPractice: ((GestureEvent) -> Void)?
    private var isPracticing: Bool { onPractice != nil }
    /// Zum Üben muss die Erkennung auch laufen, wenn die App gerade pausiert ist.
    private var isActive: Bool { settings.data.isEnabled || isPracticing }
    /// Vorn ist eine App, in der nichts passieren soll.
    private var isInExcludedApp = false
    private var appObserver: NSObjectProtocol?
    var onPermissionMissing: (() -> Void)?

    private struct MediaSession {
        enum Mode {
            case loading
            case seek(MediaController.NowPlaying)
            case arrows(sent: Int)
        }

        var id: Int
        var mode: Mode
    }

    init(settings: AppSettings) {
        self.settings = settings
        pointer.passesClicks = true
        shield.onStage = { [monitor] in monitor.setClickStage($0, isOwned: $1, time: $2) }
        runner.onPermissionMissing = { [weak self] in self?.onPermissionMissing?() }
        runner.onNotice = { [weak self] in self?.show($0) }
        monitor.onEvents = { [weak self] events in events.forEach { self?.handle($0) } }
        monitor.onGestureTouches = { [weak self] in
            self?.hud.showTouches($0)
            self?.chooser.showTouches($0)
        }
        GlobalHotKeys.shared.onPress = { [weak self] id in
            guard let self, let preset = self.settings.data.allPresets.first(where: { $0.id == id }) else { return }
            self.chooser.close()
            self.activate(preset)
        }
        chooser.onChoose = { [weak self] in self?.settings.data.presetID = $0.id }
        countdown.onFinish = { [weak self] in
            self?.show(MacroRunner.Notice(symbol: "timer", text: String(localized: "Time's up")), for: 8)
        }
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let id = app?.bundleIdentifier
            MainActor.assumeIsolated { self?.checkFrontApp(id) }
        }
        applySettings()
    }

    private func checkFrontApp(_ id: String?) {
        let isExcluded = id.map(settings.data.excludedApps.contains) ?? false
        guard isExcluded != isInExcludedApp else { return }
        isInExcludedApp = isExcluded
        monitor.setSuspendsGestures(isExcluded, for: .excludedApp)
        updateHotKeys()
    }

    private func updateHotKeys() {
        GlobalHotKeys.shared.update(
            settings.data.isEnabled && !isPracticing && !isInExcludedApp ? settings.data.presetShortcuts : [:])
    }

    func applySettings() {
        hud.setTransparency(settings.data.transparency)
        monitor.update(
            config: settings.engineConfig, modifiers: settings.modifierFlags,
            measuresGrams: settings.data.pressureMode == .grams)
        isActive ? monitor.start() : monitor.stop()
        checkFrontApp(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        updateHotKeys()
    }

    /// `nil` beendet das Üben.
    func practice(_ onEvent: ((GestureEvent) -> Void)?) {
        // Eine laufende Geste darf nicht über den Wechsel hinweg weiterwirken.
        monitor.cancelGestures()
        finish()
        hud.hide(after: 0)
        chooser.close()
        onPractice = onEvent
        applySettings()
    }

    func restartAfterWake() {
        countdown.refresh()
        guard isActive else { return }
        monitor.restart()
    }

    func shutDown() {
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        monitor.stop()
        finish()
        shield.hide()
        pointer.invalidate()
    }

    func notify(symbol: String, text: String) {
        show(MacroRunner.Notice(symbol: symbol, text: text), for: 2.5)
    }

    func test(_ action: MacroAction) {
        perform(action)
    }

    // MARK: - Ereignisse

    private func handle(_ event: GestureEvent) {
        defer { onPractice?(event) }
        switch event {
        case .clickExpected:
            expectClick()
        case .clickDismissed:
            shield.hide()
        case .armed:
            haptic()
        case .sliderBegan(let function):
            begin()
            lastTravel = 0
            haptic()
            monitor.setFollowsGesture(false)
            startSlider(function)
        case .sliderChanged(let function, let travel):
            moveSlider(function, travel)
        case .sliderEnded(let function, let travel):
            if function == .media { endMedia(travel) }
            finish()
            hud.hide(after: 0.6)
        case .actionBegan(let zone):
            begin()
            pressLevel = 0
            haptic()
            showGrid(selected: field(zone)?.id)
        case .browseBegan:
            begin()
            pressLevel = 0
            haptic()
            showGrid(selected: nil, browses: true)
        case .actionChanged(let zone):
            if zone != nil { haptic() }
            hud.selectField(zone.flatMap(field)?.id)
        case .actionPressed(let level):
            // Bei Klickstufen klickt das Trackpad schon selbst.
            if settings.data.pressureMode == .grams { haptic(level > pressLevel ? .strong : .medium) }
            pressLevel = level
            hud.pressField(level: level)
        case .actionPending(let zone):
            hud.showPending(zone.flatMap(field)?.id, for: max(0, settings.data.pendingDuration - GestureEngine.pendingDelay))
        case .actionHolding(let duration):
            hud.showHold(duration)
        case .actionCommitted(let zone):
            let field = field(zone)
            // Ohne Force Touch gibt es keine Stufen, dann gilt die erste Aktion des Felds.
            commit(settings.pressureMode == .off
                ? field?.mainAction : field?.action(at: pressLevel, startsWithClick: settings.data.startsWithClick))
        case .actionTriggered(let zone, let level):
            let field = field(zone)
            trigger(settings.pressureMode == .off
                ? field?.mainAction : field?.action(at: level, startsWithClick: settings.data.startsWithClick))
        case .actionReleased:
            endTrigger()
        case .actionCancelled, .timerCancelled:
            finish()
            hud.hide(after: 0)
        case .chooserBegan:
            begin()
            haptic()
            hud.hide(after: 0)
            chooser.show(settings.data)
            monitor.setFollowsGesture(true)
        case .chooserChanged(let index):
            if index != nil { haptic() }
            chooser.highlight(index)
        case .chooserCommitted(let index):
            finish(keepsPointer: true)
            haptic()
            let preset = chooser.preset(at: index)
            chooser.close()
            if let preset, !isPracticing { settings.data.presetID = preset.id }
            releasePointer(after: 0.3)
        case .chooserOpened:
            finish(keepsPointer: true)
            // Ab jetzt gelten Klicks wieder, und zwar der Auswahl.
            shield.hide()
            if isPracticing { chooser.close() } else { chooser.makeInteractive() }
            releasePointer(after: 0.3)
        case .chooserCancelled:
            finish()
            chooser.close()
        case .timerBegan:
            begin()
            monitor.setFollowsGesture(false)
            timerHours = 0
            hud.showTimer(hours: 0, minutes: 0)
        case .timerChanged(let hours, let minutes):
            haptic(hours == timerHours ? .medium : .strong)
            timerHours = hours
            hud.showTimer(hours: hours, minutes: minutes)
        case .timerCommitted(let hours, let minutes):
            finish()
            haptic(.strong)
            let total = hours * 60 + minutes
            if !isPracticing { countdown.start(minutes: total) }
            show(MacroRunner.Notice(
                symbol: "timer",
                text: isPracticing
                    ? String(localized: "Practice timer: \(CountdownTimer.text(minutes: total))")
                    : String(localized: "Timer set: \(CountdownTimer.text(minutes: total))")))
        }
    }

    private func begin() {
        gestureCount += 1
        pointer.passesClicks = true
        chooser.close()
        holdPointer()
        shield.show()
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [monitor] _ in
            monitor.cancelIfStalled()
        }
    }

    /// Der Klick, der gleich eine Geste beginnt, soll die App darunter nicht treffen.
    private func expectClick() {
        expectedClicks += 1
        let (click, gesture) = (expectedClicks, gestureCount)
        shield.show()
        // Falls das Trackpad nichts mehr meldet: nie länger als nötig im Weg liegen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
            if click == expectedClicks, gesture == gestureCount { shield.hide() }
        }
    }

    private func holdPointer() {
        pointer.engage()
        idleSince = nil
        guard failsafe == nil else { return }
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        failsafe = timer
    }

    /// Was auch schiefgeht: Ohne laufende Geste bekommt man die Maus nach spätestens zwei
    /// Sekunden zurück.
    private func checkPointer() {
        guard pointer.isEngaged else {
            failsafe?.invalidate()
            failsafe = nil
            return
        }
        guard !monitor.isGesturing else { return idleSince = nil }
        let since = idleSince ?? Date()
        idleSince = since
        guard Date().timeIntervalSince(since) >= 1.5 else { return }
        pointer.release()
        pointer.passesClicks = true
        shield.hide()
    }

    private func finish(keepsPointer: Bool = false) {
        watchdog?.invalidate()
        watchdog = nil
        if !keepsPointer { releasePointer(after: 0) }
        monitor.setFollowsGesture(false)
        media = nil
        level = nil
    }

    /// Ein Klick, der beim Abheben entsteht, soll nichts mehr treffen.
    private func releasePointer(after delay: Double) {
        guard delay > 0 else {
            pointer.release()
            shield.hide()
            return
        }
        let gesture = gestureCount
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [self] in
            guard gesture == gestureCount else { return }
            pointer.release()
            shield.hide()
        }
    }

    // MARK: - Aktionen

    private func showGrid(selected: UUID?, browses: Bool = false) {
        let grid = settings.data.activeGrid
        hud.showGrid(
            grid, size: monitor.trackpadSize, selected: selected,
            press: GridPress(
                mode: settings.pressureMode, startsWithClick: settings.data.startsWithClick,
                thresholds: Dictionary(uniqueKeysWithValues: grid.fields.map { ($0.id, settings.thresholds(of: $0)) }),
                presetName: browses ? settings.data.preset.name : nil))
        monitor.setFollowsGesture(true)
    }

    private func field(_ zone: Int) -> GridField? {
        let fields = settings.data.activeGrid.fields
        return fields.indices.contains(zone) ? fields[zone] : nil
    }

    /// Presets wechselt die App selbst, alles andere führt `runner` aus.
    private func perform(_ action: MacroAction) {
        guard action.kind == .switchPreset else { return show(runner.run(action)) }
        guard !action.parameter.isEmpty else {
            hud.hide(after: 0)
            chooser.show(settings.data)
            return chooser.makeInteractive()
        }
        let next = action.parameter == MacroAction.nextPreset
            ? settings.data.nextPreset
            : settings.data.allPresets.first { $0.id == action.parameter }
        guard let next else {
            return show(MacroRunner.Notice(
                symbol: "questionmark.square.dashed", text: String(localized: "This preset no longer exists")))
        }
        activate(next)
    }

    /// Zeigt gleich, was jetzt wo liegt.
    private func activate(_ preset: GridPreset) {
        settings.data.presetID = preset.id
        hud.showPreset(preset.name, settings.data.activeGrid, size: monitor.trackpadSize)
        hud.hide(after: 1.6)
    }

    private func commit(_ action: MacroAction?) {
        guard let action else {
            finish()
            return hud.hide(after: 0)
        }
        // Die Maus bleibt gesperrt, bis die Aktion ausgelöst ist. Sonst träfen ein Klick
        // beim Abheben oder nachlaufendes Scrollen das Fenster unter dem Zeiger.
        finish(keepsPointer: true)
        haptic()
        hud.confirm()
        let runs = !isPracticing
        let gesture = gestureCount
        // Erst die Auswahl ausblenden, damit sie nicht auf Screenshots landet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [self] in
            // Vorher weg damit: Manche Aktionen suchen das Fenster unter dem Zeiger.
            if gesture == gestureCount { shield.hide() }
            if runs { perform(action) }
            if gesture == gestureCount { releasePointer(after: 0.2) }
        }
    }

    /// Ohne Einblendung und ohne Wartezeit. Der Finger liegt noch, deshalb bleiben Zeiger und
    /// Klicks gesperrt, bis er abhebt.
    private func trigger(_ action: MacroAction?) {
        gestureCount += 1
        finish(keepsPointer: true)
        hud.hide(after: 0)
        chooser.close()
        haptic()
        pointer.passesClicks = false
        holdPointer()
        shield.hide()
        if let action, !isPracticing { perform(action) }
        let gesture = gestureCount
        // Wer den Finger liegen lässt, will den Zeiger irgendwann zurück.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
            if gesture == gestureCount { endTrigger() }
        }
    }

    private func endTrigger() {
        guard !pointer.passesClicks else { return }
        pointer.release()
        pointer.passesClicks = true
    }

    private func show(_ notice: MacroRunner.Notice?, for duration: Double = 1.4) {
        guard let notice else { return }
        hud.showNotice(symbol: notice.symbol, text: notice.text)
        hud.hide(after: duration)
    }

    // MARK: - Regler

    private func startSlider(_ function: SliderFunction) {
        switch function {
        case .volume:
            level = (VolumeController.isMuted ? 0 : VolumeController.volume) ?? practiceLevel
            showLevel(function)
        case .brightness:
            level = BrightnessController.brightness ?? practiceLevel
            showLevel(function)
        case .media:
            startMedia()
        }
        detents = DetentTracker(value: level ?? 0)
    }

    private func moveSlider(_ function: SliderFunction, _ travel: Double) {
        let delta = travel - lastTravel
        lastTravel = travel
        if function == .media { return moveMedia(travel) }
        guard let old = level else { return }

        // Schrittweise rechnen: Am Anschlag reagiert die Gegenrichtung sofort.
        let new = min(max(old + delta, 0), 1)
        guard new != old else { return }
        level = new
        // `level` läuft stufenlos mit dem Finger, gesetzt wird nur die eingerastete Stufe.
        guard let step = detents.update(new) else { return }
        if isPracticing {
            // Nur anzeigen.
        } else if function == .volume {
            if VolumeController.isMuted, step > 0 { VolumeController.isMuted = false }
            volumeWriter.set(step)
        } else {
            brightnessWriter.set(step)
        }
        haptic()
        hud.showLevel(function, step)
    }

    /// Damit sich die Geste auch ohne regelbares Gerät üben lässt.
    private var practiceLevel: Double? { isPracticing ? 0.5 : nil }

    private func showLevel(_ function: SliderFunction) {
        if let level {
            hud.showLevel(function, level)
        } else {
            hud.showNotice(
                symbol: function.symbol,
                text: function == .volume
                    ? String(localized: "This audio device has no volume control")
                    : String(localized: "No adjustable display found"))
        }
    }

    // MARK: - Medien

    private func startMedia() {
        mediaCounter += 1
        let id = mediaCounter
        guard settings.data.mediaMode == .automatic else {
            media = MediaSession(id: id, mode: .arrows(sent: 0))
            return hud.showSkip(steps: 0)
        }
        guard !isPracticing else {
            media = MediaSession(id: id, mode: .seek(.sample))
            return moveMedia(0)
        }
        media = MediaSession(id: id, mode: .loading)
        hud.showSkip(steps: 0)
        MediaController.nowPlaying { [weak self] info in
            guard let self, self.media?.id == id else { return }
            if let info {
                self.media?.mode = .seek(info)
            } else {
                self.media?.mode = .arrows(sent: 0)
            }
            self.moveMedia(self.lastTravel)
        }
    }

    private func moveMedia(_ travel: Double) {
        switch media?.mode {
        case .seek(let info):
            hud.showSeek(
                title: info.title, position: Self.target(info, travel), duration: info.duration ?? 0)
        case .arrows(let sent):
            let steps = Int((travel / 0.06).rounded(.towardZero))
            guard steps != sent else { return }
            if !isPracticing {
                for _ in 0..<abs(steps - sent) { KeySender.arrow(right: steps > sent) }
            }
            media?.mode = .arrows(sent: steps)
            haptic()
            hud.showSkip(steps: steps)
        case .loading, nil:
            break
        }
    }

    private func endMedia(_ travel: Double) {
        guard !isPracticing, case .seek(let info) = media?.mode, abs(travel) > 0.005 else { return }
        MediaController.seek(to: Self.target(info, travel))
    }

    /// Kurze Titel lassen sich ganz durchfahren, bei Filmen bleibt es feiner:
    /// Dort entspricht die volle Breite einem Viertel der Laufzeit.
    private static func target(_ info: MediaController.NowPlaying, _ travel: Double) -> Double {
        let duration = info.duration ?? 0
        let range = min(duration, max(300, duration / 4))
        return min(max(info.position + travel * range, 0), max(duration - 1, 0))
    }

    private func haptic(_ strength: HapticStrength = .medium) {
        guard settings.data.haptics else { return }
        monitor.click(strength)
    }
}
