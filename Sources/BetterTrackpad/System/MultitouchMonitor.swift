import AppKit
import CMultitouch
import CoreGraphics
import Foundation
import GestureCore

/// Liest die Finger direkt vom Trackpad und füttert damit die Gestenerkennung.
///
/// Die Rohdaten kommen auf einem eigenen Thread. Nur echte Gesten-Ereignisse
/// wechseln auf den Haupt-Thread; im Normalbetrieb bleibt dieser also unberührt.
final class MultitouchMonitor: @unchecked Sendable {
    static let shared = MultitouchMonitor()

    /// Warum gerade keine Gesten beginnen dürfen.
    enum Suspension: CaseIterable { case tester, mouse, tutorial, excludedApp }

    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (UnsafeMutableRawPointer, BTContactCallback) -> Void
    private typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    private typealias Stop = @convention(c) (UnsafeMutableRawPointer) -> Int32
    private typealias SupportsForce = @convention(c) (UnsafeMutableRawPointer) -> Bool
    private typealias Dimensions = @convention(c) (
        UnsafeMutableRawPointer, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>
    ) -> Int32

    private let library = DynamicLibrary(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport")

    private let lock = NSLock()
    // Durch `lock` geschützt:
    private var engines: [UnsafeMutableRawPointer: GestureEngine] = [:]
    private var config = EngineConfig(grid: [])
    /// Trackpads, die den Druck messen.
    private var forceDevices: Set<UnsafeMutableRawPointer> = []
    private var measuresGrams = false
    private var clickStages = ClickStageEstimator(
        deepClick: UserDefaults.standard.double(forKey: MultitouchMonitor.deepClickKey))
    private var palmFilters: [UnsafeMutableRawPointer: PalmFilter] = [:]
    private var modifiers: CGEventFlags = .maskCommand
    private var reportsTouches = false
    private var followsGesture = false
    private var reportInterval = 1.0 / 75
    private var suspensions: Set<Suspension> = []
    /// Trackpads, auf denen beim Einschalten schon ein Finger lag. Der meint keine Geste, sonst
    /// löste etwa ⌘C mit aufliegendem Finger eine aus.
    private var unsettled: Set<UnsafeMutableRawPointer> = []
    private var ignored: Set<UnsafeMutableRawPointer> = []
    /// Meldet dem Haupt-Thread, sobald die letzte Geste zu Ende ist.
    private var awaitsEnd = false
    private var lastReport = (time: 0.0, touches: [Touch]())
    private var lastFrame = ProcessInfo.processInfo.systemUptime

    /// Das Trackpad der letzten Geste; dort soll es auch klicken.
    private var activeDevice: UnsafeMutableRawPointer?

    // Nur vom Haupt-Thread benutzt:
    @MainActor private lazy var haptics = TrackpadHaptics(library: library)
    private var devices: [UnsafeMutableRawPointer] = []
    private var screenObserver: NSObjectProtocol?
    @MainActor private lazy var gate: KeyGate = {
        let gate = KeyGate()
        gate.onChange = { [weak self] _ in self?.updateListening() }
        return gate
    }()
    /// Ob die Trackpads gerade etwas melden.
    @MainActor private(set) var isListening = false
    /// Mit der Taste als Auslöser reicht es, auf das Trackpad zu hören, solange sie gehalten wird.
    @MainActor private var needsKey = false
    @MainActor private var pendingStop: DispatchWorkItem?
    /// Nach dem Loslassen: Wer gleich wieder drückt, soll nicht jedes Mal neu anfangen.
    private static let stopDelay = 0.4
    /// Alte Listen bleiben bewusst am Leben: Ein letzter Callback nach dem Stoppen
    /// darf kein freigegebenes Gerät treffen.
    private var deviceLists: [CFArray] = []
    var onEvents: (@MainActor ([GestureEvent]) -> Void)?
    var onTouches: (@MainActor ([Touch]) -> Void)?
    /// Die Finger der laufenden Geste, solange `setFollowsGesture` an ist.
    var onGestureTouches: (@MainActor ([Touch]) -> Void)?

    private(set) var trackpadSize = TrackpadSize.fallback
    var hasTrackpad: Bool { !devices.isEmpty }
    /// Ohne Force Touch kommt kein Druck an, dann gilt die Einstellung nicht.
    private(set) var sensesPressure = true

    private static let relevantModifiers: CGEventFlags = [
        .maskCommand, .maskAlternate, .maskControl, .maskShift, .maskSecondaryFn,
    ]

    /// Ohne `measuresGrams` steht in `Touch.pressure` die Klickstufe des Trackpads.
    @MainActor func update(config: EngineConfig, modifiers: CGEventFlags, measuresGrams: Bool) {
        needsKey = config.activation == .key
        defer { updateGate() }
        let events = lock.withLock { () -> [GestureEvent] in
            var events: [GestureEvent] = []
            // Gesten merken sich ihr Feld als Index, der gilt im neuen Raster nicht mehr.
            let hasChanged = config.grid != self.config.grid || config.choices != self.config.choices
            for (key, engine) in engines where hasChanged && engine.isActive {
                events += engines[key]?.reset() ?? []
            }
            self.config = config
            self.modifiers = modifiers
            self.measuresGrams = measuresGrams
            for key in engines.keys { engines[key]?.config = engineConfig(for: key) }
            return events
        }
        deliver(events)
    }

    // Unter dem alten Namen „deepClickWeight“ steht oft ein viel zu hoher Wert.
    private static let deepClickKey = "deepClickGrams"

    /// Was `ClickShield` meldet, siehe `ClickStageEstimator.report`.
    func setClickStage(_ stage: Int, isOwned: Bool, time: Double) {
        let learned = lock.withLock { () -> Double? in
            let old = clickStages.deepClick
            clickStages.report(stage, isOwned: isOwned, time: time)
            return clickStages.deepClick == old ? nil : clickStages.deepClick
        }
        if let learned { UserDefaults.standard.set(learned, forKey: Self.deepClickKey) }
    }

    @MainActor func setReportsTouches(_ enabled: Bool) {
        lock.withLock { reportsTouches = enabled }
        updateListening()
    }

    // MARK: - Nur hören, wenn nötig

    @MainActor private func updateGate() {
        if needsKey, !devices.isEmpty {
            gate.start(lock.withLock { modifiers })
        } else {
            gate.stop()
        }
        updateListening()
    }

    /// Schaltet die Trackpads ein, sobald eine Geste beginnen kann oder ein Fenster die Finger
    /// zeigt, und danach wieder aus.
    @MainActor private func updateListening() {
        pendingStop?.cancel()
        pendingStop = nil
        let isGesturing = lock.withLock { () -> Bool in
            let isActive = engines.values.contains { $0.isActive }
            awaitsEnd = isActive
            return isActive
        }
        let isNeeded = !devices.isEmpty && (!needsKey || gate.isHeld || isGesturing || lock.withLock { reportsTouches })
        guard isNeeded != isListening else { return }
        if isNeeded { return setListening(true) }
        let stop = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.pendingStop = nil
                self?.setListening(false)
            }
        }
        pendingStop = stop
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.stopDelay, execute: stop)
    }

    @MainActor private func setListening(_ isOn: Bool) {
        guard isOn != isListening else { return }
        isListening = isOn
        guard let register = library.symbol(
                isOn ? "MTRegisterContactFrameCallback" : "MTUnregisterContactFrameCallback", as: Register.self)
        else { return }
        let startDevice = library.symbol("MTDeviceStart", as: Start.self)
        let stopDevice = library.symbol("MTDeviceStop", as: Stop.self)
        if isOn {
            // Mit Taste zählt nur, wer erst danach aufsetzt.
            lock.withLock { unsettled = needsKey ? Set(devices) : [] }
            for device in devices {
                register(device, contactCallback)
                _ = startDevice?(device, 0)
            }
            return
        }
        // Ohne Lock stoppen, sonst könnten wir auf den eigenen Callback warten.
        for device in devices {
            register(device, contactCallback)
            _ = stopDevice?(device)
        }
        // Vom Abheben kommt jetzt nichts mehr an.
        cancelGestures()
        lock.withLock {
            unsettled = []
            ignored = []
            palmFilters = [:]
            lastReport = (0, [])
        }
    }

    var isGesturing: Bool { lock.withLock { engines.values.contains { $0.isActive } } }

    /// Zum Ausprobieren des Drucks: Finger melden, aber keine Gesten beginnen.
    func setSuspendsGestures(_ enabled: Bool, for reason: Suspension) {
        // Zuerst abbrechen, sonst hielte die Erkennung die Pause für ein Abheben.
        if enabled { cancelGestures() }
        lock.withLock { _ = enabled ? suspensions.insert(reason).inserted : suspensions.remove(reason) != nil }
    }

    func setFollowsGesture(_ enabled: Bool) {
        lock.withLock {
            // Ein ruhender Finger zählt nicht als Änderung, soll aber sofort erscheinen.
            if enabled, !followsGesture { lastReport = (0, []) }
            followsGesture = enabled
        }
    }

    /// Bis zu 120 Bilder pro Sekunde. Etwas Luft, denn das Trackpad meldet sich nicht genau im
    /// Takt des Bildschirms, und sonst fiele jedes zweite Bild aus.
    @MainActor private func adoptRefreshRate() {
        let rate = NSScreen.screens.map(\.maximumFramesPerSecond).max() ?? 60
        lock.withLock { reportInterval = 1 / (Double(max(rate, 60)) * 1.25) }
    }

    @MainActor func click(_ strength: HapticStrength) {
        haptics.click(strength, on: lock.withLock { activeDevice })
    }

    @MainActor func start() {
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [self] _ in MainActor.assumeIsolated { adoptRefreshRate() } }
        }
        adoptRefreshRate()
        guard devices.isEmpty,
              let createList = library.symbol("MTDeviceCreateList", as: CreateList.self),
              let list = createList()?.takeRetainedValue()
        else { return }
        deviceLists.append(list)
        let supportsForce = library.symbol("MTDeviceSupportsForce", as: SupportsForce.self)

        for index in 0..<CFArrayGetCount(list) {
            guard let value = CFArrayGetValueAtIndex(list, index) else { continue }
            let device = UnsafeMutableRawPointer(mutating: value)
            let size = dimensions(of: device)
            // Die Magic Mouse ist hochkant und zu schmal für Felder.
            guard size.width > size.height, size.height > 30 else { continue }
            let sensesForce = supportsForce?(device) ?? false
            if devices.isEmpty { (trackpadSize, sensesPressure) = (size, sensesForce) }
            // Mit mehreren Trackpads bleibt die Einstellung sichtbar, sobald eines sie nutzt.
            sensesPressure = sensesPressure || sensesForce
            devices.append(device)
            lock.withLock {
                if sensesForce { forceDevices.insert(device) }
                engines[device] = GestureEngine(config: engineConfig(for: device), size: size)
            }
            haptics.open(device)
        }
        updateGate()
    }

    @MainActor func stop() {
        pendingStop?.cancel()
        pendingStop = nil
        gate.stop()
        setListening(false)
        haptics.closeAll()
        devices = []
        cancelGestures()
        lock.withLock {
            engines = [:]
            forceDevices = []
            palmFilters = [:]
            activeDevice = nil
        }
    }

    /// Nach dem Ruhezustand liefern alte Geräteverbindungen oft nichts mehr.
    @MainActor func restart() {
        stop()
        start()
    }

    func cancelGestures() {
        let events = lock.withLock { () -> [GestureEvent] in
            var events: [GestureEvent] = []
            for key in engines.keys { events += engines[key]?.reset() ?? [] }
            return events
        }
        deliver(events)
    }

    /// Sicherheitsnetz: Bleiben mitten in einer Geste die Daten aus, Geste beenden.
    func cancelIfStalled() {
        let now = ProcessInfo.processInfo.systemUptime
        if lock.withLock({ now - lastFrame > 0.4 }) { cancelGestures() }
    }

    fileprivate func handleFrame(
        device: UnsafeMutableRawPointer, contacts: UnsafeBufferPointer<BTContact>, time: Double
    ) {
        let landed = contacts.filter { $0.state == 4 || $0.state == 5 }

        lock.lock()
        let fingers = palmFilters[device, default: PalmFilter()].fingers(
            in: landed.map {
                (id: $0.identifier, width: Double(min($0.majorAxis, $0.minorAxis)), pressure: Double($0.pressure))
            },
            active: engines[device]?.activeTouchID)
        // Den ersten Klick kennt das System immer, auch wenn er einer anderen App gilt.
        let isClicked = !measuresGrams && !fingers.isEmpty
            && CGEventSource.buttonState(.hidSystemState, button: .left)
        let pressing = landed.filter { fingers.contains($0.identifier) }
        // Dieselbe Uhr wie bei `NSEvent.timestamp`.
        lastFrame = ProcessInfo.processInfo.systemUptime
        let stage = Double(clickStages.stage(
            isClicked: isClicked, weight: pressing.map { Double($0.pressure) }.max() ?? 0, time: lastFrame))
        let touches = pressing.map {
            Touch(
                id: Int($0.identifier),
                x: Double($0.normalized.position.x),
                y: Double($0.normalized.position.y),
                pressure: measuresGrams ? Double($0.pressure) : stage, weight: Double($0.pressure))
        }
        if unsettled.contains(device), !landed.isEmpty {
            unsettled.remove(device)
            if landed.contains(where: { $0.state == 5 }) { ignored.insert(device) }
        }
        if landed.isEmpty { ignored.remove(device) }
        let required = modifiers
        let events = engines[device]?.process(
            touches: !suspensions.isEmpty || ignored.contains(device) ? [] : touches, time: time,
            modifierHeld: { Self.areHeld(required) },
            isBusy: Self.isBusy, isTyping: Self.isTyping) ?? []
        if !events.isEmpty { activeDevice = device }
        let isFollowed = followsGesture && device == activeDevice
        let isReported = reportsTouches
        let report = (isReported || isFollowed) && isWorthReporting(touches)
        let hasEnded = awaitsEnd && !(engines[device]?.isActive ?? false)
        if hasEnded { awaitsEnd = false }
        lock.unlock()

        deliver(events)
        if hasEnded { DispatchQueue.main.async { [self] in MainActor.assumeIsolated { updateListening() } } }
        if report {
            DispatchQueue.main.async { [self, touches] in
                if isReported { onTouches?(touches) }
                if isFollowed { onGestureTouches?(touches) }
            }
        }
    }

    /// Nur mit `lock` aufrufen.
    private func engineConfig(for device: UnsafeMutableRawPointer) -> EngineConfig {
        var config = config
        guard !forceDevices.contains(device) else { return config }
        config.browsePressure = nil
        config.minimumWeight = 0
        for index in config.grid.indices {
            config.grid[index].minimumPressure = 0
            config.grid[index].levels = []
            config.grid[index].emptyLevels = []
        }
        return config
    }

    /// Höchstens so oft, wie der Bildschirm zeichnet, und nur bei Änderungen. Nur mit `lock` aufrufen.
    private func isWorthReporting(_ touches: [Touch]) -> Bool {
        guard touches != lastReport.touches,
              touches.count != lastReport.touches.count || lastFrame - lastReport.time > reportInterval
        else { return false }
        lastReport = (lastFrame, touches)
        return true
    }

    /// Ob genau diese Tasten gehalten werden und keine weitere.
    static func areHeld(_ required: CGEventFlags) -> Bool {
        CGEventSource.flagsState(.hidSystemState).intersection(relevantModifiers) == required
    }

    /// Beim Tippen liegen Daumen und Handballen oft auf dem Trackpad, und mit
    /// gedrückter Maustaste wird gezogen.
    private static func isBusy() -> Bool {
        CGEventSource.buttonState(.hidSystemState, button: .left)
            || CGEventSource.buttonState(.hidSystemState, button: .right)
            || isTyping()
    }

    private static func isTyping() -> Bool {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < 1
    }

    private func deliver(_ events: [GestureEvent]) {
        guard !events.isEmpty else { return }
        DispatchQueue.main.async { [self] in onEvents?(events) }
    }

    private func dimensions(of device: UnsafeMutableRawPointer) -> TrackpadSize {
        guard let read = library.symbol("MTDeviceGetSensorSurfaceDimensions", as: Dimensions.self)
        else { return .fallback }
        var width: Int32 = 0
        var height: Int32 = 0
        // Angaben in Hundertstelmillimetern.
        guard read(device, &width, &height) == 0, width > 0, height > 0 else { return .fallback }
        return TrackpadSize(width: Double(width) / 100, height: Double(height) / 100)
    }
}

private let contactCallback: BTContactCallback = { device, contacts, count, time, _ in
    guard let device else { return }
    MultitouchMonitor.shared.handleFrame(
        device: device,
        contacts: UnsafeBufferPointer(start: contacts, count: contacts == nil ? 0 : Int(count)),
        time: time)
}
