import Foundation

/// Erkennt Gesten auf den Feldern des Rasters aus rohen Fingerkontakten.
///
/// Eine Geste beginnt nur, wenn genau ein Finger auf einem Feld aufsetzt und die Taste
/// gehalten wird oder, je nach Einstellung, der Finger kurz still liegt. Für den Timer
/// muss er immer still liegen. Ist ein Druck eingestellt, zählt der Finger erst, sobald er
/// so fest drückt. Leere Zellen bleiben normales Trackpad.
public struct GestureEngine {
    private struct Start {
        var id: Int
        /// Index in `EngineConfig.grid`.
        var zone: Int
        var origin: Touch
        var time: Double
    }

    /// Wie fest gerade gedrückt wird. Es zählt der höchste Druck der letzten Augenblicke,
    /// denn beim Abheben lässt er immer nach.
    private struct Press {
        /// An einer leeren Stelle begonnen: Nur Felder mit genau dieser Stufe sind wählbar.
        var browses = false
        var level = 0
        /// Die erste Stufe gilt sofort, denn auf den Beginn hat man schon gewartet.
        var hasLevel = false
        /// Eine andere Stufe, die noch nicht lange genug gedrückt ist.
        var change: (level: Int, since: Double)?
        /// 1, wenn ein Klick die Geste begann: Darunter fällt sie auch bei weniger Druck nicht.
        var floor = 0
        /// Seit wann dieselbe Aktion gewählt ist, sofern Halten sie auslösen kann.
        var heldSince: Double?
        /// Das Feld, auf dem der Finger liegt, obwohl es sich nicht direkt wählen lässt.
        var pending: Pending?
        private var recent: [(time: Double, pressure: Double)] = []

        // `add` behält vor jedem neuen Wert nur höhere. Der größte steht also vorn.
        var pressure: Double { recent.first?.pressure ?? 0 }

        mutating func add(_ pressure: Double, at time: Double) {
            recent.removeAll { time - $0.time > GestureEngine.liftDuration || $0.pressure <= pressure }
            recent.append((time, pressure))
        }
    }

    private struct Pending {
        var zone: Int
        var touch: Touch
        var time: Double
        var isReported = false
    }

    private enum State {
        case idle
        /// `pressedAt` ist `nil`, solange der Finger zu leicht aufliegt.
        case candidate(Start, pressedAt: Double?)
        /// Liegt still auf einem Feld und wartet auf den Klick, siehe `startLevel`.
        case expecting(Start, pressedAt: Double?)
        /// Liegt schon länger auf dem Feld. Der erste Klick gilt der App darunter, aber wer bis
        /// zum zweiten durchdrückt, meint das Feld.
        case waiting(Start, pressedAt: Double?)
        /// Der Finger lag still genug, hat sich aber noch nicht bewegt.
        case armed(Start)
        /// `base` fehlt, bis sich der Finger bewegt: Wer drückt und wieder locker lässt,
        /// verrutscht dabei etwas. Dann beendet auch nur das Abheben die Geste.
        case slider(Start, isHorizontal: Bool, SliderFunction, base: Double?, travel: Double, isPressed: Bool)
        case action(Start, Int?, Press, hasMoved: Bool, releasedAt: Double?)
        case choosing(Start, Int?, hasMoved: Bool)
        case timer(Start, TimerDial, last: Touch, releasedAt: Double?)
        /// Schon ausgelöst; warten, bis alle Finger weg sind.
        case triggered
        /// Diese Berührung ist keine Geste; warten, bis alle Finger weg sind.
        case rejected
    }

    /// So spät darf die Taste nach dem Aufsetzen noch dazukommen.
    static let modifierGrace = 0.15
    /// Taste und Finger werden oft fast gleichzeitig losgelassen.
    static let releaseGrace = 0.18
    static let actionDwell = 0.04
    static let sliderDeadZone = 1.5 // mm
    static let sidewaysLimit = 3.0 // mm
    /// So lange muss der Finger mit gehaltener Taste auf dem Timer still liegen.
    /// Ohne Taste gilt die eingestellte Dauer, dies ist ihr Standardwert.
    public static let keyRestDuration = 0.3
    static let restTolerance = 1.5 // mm
    /// Danach gilt der Finger als abgelegt und bewegt wieder den Zeiger.
    static let forgottenAfter = 1.5
    /// Wer eine Auswahl ansieht, braucht länger. Danach war es wohl keine Absicht.
    static let chooserForgottenAfter = 6.0
    static let choosingDistance = 2.0 // mm
    /// So lange dauert das Abheben höchstens. Wer länger leichter drückt, meint es so.
    static let liftDuration = 0.25
    /// Darunter liegt ein Finger nur auf.
    public static let minimumBrowsePressure = 40.0
    static let browseDuration = 0.5
    /// Der erste Klick kommt bei etwa 118 g, ein aufgelegter Finger bleibt unter 50 g. Dazwischen
    /// bleibt Zeit, den Klick abzufangen, bevor er die App darunter trifft.
    static let pressingWeight = 60.0
    public static let standardPendingDuration = 0.5
    /// Wer nur darüberschiebt, soll vom Warten nichts sehen.
    public static let pendingDelay = 0.1
    /// Steht für eine Stelle ohne Feld.
    private static let emptyZone = -1
    /// Wer drückt, zittert: Erst deutlich darunter gilt der Finger als losgelassen.
    static let pressureHysteresis = 0.7

    public var config: EngineConfig
    public var size: TrackpadSize
    private var state: State = .idle
    /// Der Druck seit dem Aufsetzen. Wer sofort fest drückt, hat beim Beginn der Geste schon
    /// die richtige Stufe, auch wenn der Finger dann gerade wieder abhebt.
    private var landing = Press()
    /// Ohne Haltetaste: Der Finger drückt schon, gleich kommt der Klick.
    private var isPressing = false

    public init(config: EngineConfig, size: TrackpadSize = .fallback) {
        self.config = config
        self.size = size
    }

    public var isActive: Bool {
        switch state {
        case .slider, .action, .choosing, .timer: return true
        case .idle, .candidate, .expecting, .waiting, .armed, .triggered, .rejected: return false
        }
    }

    /// Der Finger der laufenden Geste.
    public var activeTouchID: Int? {
        switch state {
        case .slider(let start, _, _, _, _, _), .action(let start, _, _, _, _),
             .choosing(let start, _, _), .timer(let start, _, _, _):
            return start.id
        case .idle, .candidate, .expecting, .waiting, .armed, .triggered, .rejected: return nil
        }
    }

    /// `isBusy` meldet, dass gerade getippt oder eine Maustaste gedrückt wird. Dann
    /// darf ein ruhender Finger keine Geste beginnen. An leeren Stellen zählt nur das
    /// Tippen, denn festes Drücken klickt dort immer auch.
    public mutating func process(
        touches: [Touch],
        time: Double,
        modifierHeld: () -> Bool,
        isBusy: () -> Bool = { false },
        isTyping: () -> Bool = { false }
    ) -> [GestureEvent] {
        let events = advance(touches, time, modifierHeld, isBusy, isTyping)
        return events + updatePressing(touches)
    }

    /// Meldet den Klick an, sobald der Finger zu drücken beginnt, und sagt ihn wieder ab, wenn
    /// daraus nichts wird.
    private mutating func updatePressing(_ touches: [Touch]) -> [GestureEvent] {
        guard case .candidate(let start, _) = state, let touch = touches.first else {
            guard isPressing else { return [] }
            isPressing = false
            switch state {
            // Hier geht es mit dem Klick weiter.
            case .expecting, .slider, .action, .choosing, .timer, .triggered: return []
            case .idle, .candidate, .waiting, .armed, .rejected: return [.clickDismissed]
            }
        }
        let isDue = startsWithDirectClick(start.zone) && touch.weight >= Self.pressingWeight
            && distance(touch, start.origin) <= Self.restTolerance
        guard isDue != isPressing else { return [] }
        isPressing = isDue
        return [isDue ? .clickExpected : .clickDismissed]
    }

    /// Ohne Wartezeit gilt schon der erste Klick dem Feld. Mit einer bleibt ein kurzer Klick ein
    /// gewöhnlicher und darf nicht abgefangen werden.
    private func startsWithDirectClick(_ zone: Int) -> Bool {
        config.allowsClicks && config.activation == .rest && config.pressDelay == 0 && startLevel(zone) == 1
    }

    private mutating func advance(
        _ touches: [Touch], _ time: Double,
        _ modifierHeld: () -> Bool, _ isBusy: () -> Bool, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        let needsKey = config.activation == .key
        func held() -> Bool { !needsKey || modifierHeld() }
        switch state {
        case .idle:
            landing = Press()
            fallthrough
        case .candidate, .expecting, .waiting:
            if let touch = touches.first { landing.add(touch.pressure, at: time) }
        default: break
        }
        switch state {
        case .idle:
            guard let touch = touches.first else { return [] }
            guard touches.count == 1, let zone = zone(at: touch) ?? emptyZone else {
                state = .rejected
                return []
            }
            state = .candidate(
                Start(id: touch.id, zone: zone, origin: touch, time: time),
                pressedAt: isPressed(touch, on: zone) ? time : nil)
            return []

        case .rejected:
            if touches.isEmpty { state = .idle }
            return []

        case .triggered:
            guard touches.isEmpty else { return [] }
            state = .idle
            return [.actionReleased]

        case .candidate(let start, let pressedAt):
            return advanceCandidate(start, pressedAt, touches, time, held, isBusy, isTyping)

        case .expecting(let start, let pressedAt):
            return advanceExpecting(start, pressedAt, touches, time, held, isTyping)

        case .waiting(let start, let pressedAt):
            return advanceWaiting(start, pressedAt, touches, time, held, isTyping)

        case .armed(let start):
            return advanceArmed(start, touches, time, held, isBusy)

        case .slider(let start, let isHorizontal, let function, let base, let travel, let isPressed):
            guard let touch = activeTouch(of: start, in: touches), isPressed || held() else {
                state = touches.isEmpty ? .idle : .rejected
                return [.sliderEnded(function, travel: travel)]
            }
            let moved = self.travel(of: touch, from: start, isHorizontal)
            guard let base else {
                guard distance(touch, start.origin) >= Self.sliderDeadZone else { return [] }
                state = .slider(
                    start, isHorizontal: isHorizontal, function, base: moved, travel: 0, isPressed: isPressed)
                return []
            }
            let next = moved - base
            guard abs(next - travel) > 0.0005 else { return [] }
            state = .slider(
                start, isHorizontal: isHorizontal, function, base: base, travel: next, isPressed: isPressed)
            return [.sliderChanged(function, travel: next)]

        case .action(let start, let target, let press, let hasMoved, let releasedAt):
            return advanceAction(start, target, press, hasMoved, releasedAt, touches, time, held)

        case .choosing(let start, let index, let hasMoved):
            return advanceChoosing(start, index, hasMoved, touches, time)

        case .timer(let start, let dial, let last, let releasedAt):
            return advanceTimer(start, dial, last, releasedAt, touches, time, held)
        }
    }

    /// Bricht eine laufende Geste ab, etwa beim Ruhezustand oder Ausschalten.
    public mutating func reset() -> [GestureEvent] {
        defer { (state, isPressing) = (.idle, false) }
        if isPressing { return [.clickDismissed] }
        switch state {
        case .slider(_, _, let function, _, let travel, _): return [.sliderEnded(function, travel: travel)]
        case .action: return [.actionCancelled]
        case .choosing: return [.chooserCancelled]
        case .timer: return [.timerCancelled]
        case .expecting: return [.clickDismissed]
        case .armed: return dismissal
        case .triggered: return [.actionReleased]
        case .idle, .candidate, .waiting, .rejected: return []
        }
    }

    private func zone(at touch: Touch) -> Int? {
        config.grid.firstIndex { $0.contains(touch) }
    }

    /// `nil`, wenn es das Feld nicht mehr gibt: Das Raster kann sich ändern, während ein
    /// Finger aufliegt.
    private func kind(_ zone: Int) -> GridZone.Kind? {
        config.grid.indices.contains(zone) ? config.grid[zone].kind : nil
    }

    private func isInner(_ zone: Int) -> Bool {
        config.grid.indices.contains(zone) && !config.grid[zone].touchesBorder
    }

    // MARK: - Zustände

    private mutating func advanceCandidate(
        _ start: Start, _ pressedAt: Double?, _ touches: [Touch], _ time: Double,
        _ modifierHeld: () -> Bool, _ isBusy: () -> Bool, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        guard let touch = touches.first else {
            state = .idle
            return []
        }
        guard touches.count == 1, touch.id == start.id else {
            state = .rejected
            return []
        }
        guard modifierHeld() else {
            if time - start.time > Self.modifierGrace { state = .rejected }
            return []
        }
        guard let pressedAt else { return awaitPressure(start, touch, time, modifierHeld, isTyping) }
        guard isPressed(touch, on: start.zone, wasPressed: true) else {
            state = .candidate(start, pressedAt: nil)
            return []
        }
        // Dauer und Weg zählen ab dem Druck, nicht ab dem Aufsetzen.
        var start = start
        start.time = pressedAt

        guard start.zone != Self.emptyZone else { return browse(start, touch, time, isTyping) }
        if startLevel(start.zone) > 0 || isInstant(start.zone) { return press(start, touch, time, isTyping) }
        guard config.activation == .key else { return rest(start, touch, time, isBusy, isTyping) }
        switch kind(start.zone) {
        case .slider(let function, let isHorizontal)?:
            return startSlider(start, function, isHorizontal, touch)
        case .action?:
            guard time - start.time >= Self.actionDwell else { return [] }
            state = .action(start, start.zone, landing, hasMoved: false, releasedAt: nil)
            return [.actionBegan(start.zone)]
        case .chooser?:
            guard time - start.time >= Self.actionDwell else { return [] }
            state = .choosing(start, nil, hasMoved: false)
            return [.chooserBegan]
        case .timer?:
            return rest(start, touch, time, isBusy, isTyping)
        case nil:
            state = .rejected
            return []
        }
    }

    /// Eine abgelegte Hand drückt beim Tippen auch einmal fester. Deshalb zählt der Druck
    /// nur kurz nach dem Aufsetzen und nur an derselben Stelle.
    private mutating func awaitPressure(
        _ start: Start, _ touch: Touch, _ time: Double,
        _ modifierHeld: () -> Bool, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        guard time - start.time <= Self.forgottenAfter,
              distance(touch, start.origin) <= Self.sidewaysLimit
        else {
            let isStill = distance(touch, start.origin) <= Self.sidewaysLimit
            state = isStill && waitsForSecondClick(start.zone) ? .waiting(start, pressedAt: nil) : .rejected
            return []
        }
        guard isPressed(touch, on: start.zone) else {
            // Mit gehaltener Taste sofort, sonst träfe der Klick noch die App darunter.
            let rest = config.activation == .key ? 0 : restDuration(in: start.zone)
            guard startLevel(start.zone) > 0, start.zone != Self.emptyZone, time - start.time >= rest,
                  distance(touch, start.origin) <= Self.restTolerance, modifierHeld(), !isTyping()
            else { return [] }
            state = .expecting(Start(id: start.id, zone: start.zone, origin: touch, time: time), pressedAt: nil)
            return [.clickExpected]
        }
        var pressed = start
        pressed.origin = touch
        state = .candidate(pressed, pressedAt: time)
        guard start.zone != Self.emptyZone, startLevel(start.zone) > 0 || isInstant(start.zone) else { return [] }
        // Ohne Wartezeit zählt schon dieses Bild.
        pressed.time = time
        return press(pressed, touch, time, isTyping)
    }

    /// Ein Klick beginnt die Geste, oder das Feld reagiert ohne Wartezeit.
    private mutating func press(
        _ start: Start, _ touch: Touch, _ time: Double, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        let distance = distance(touch, start.origin)
        if distance > Self.restTolerance {
            // Beim Durchdrücken rollt der Finger etwas ab. Ab dem zweiten Klick ist es Absicht.
            guard distance <= Self.sidewaysLimit, waitsForSecondClick(start.zone) else {
                state = .rejected
                return []
            }
            guard level(of: start.zone, at: landing.pressure) >= 2 else { return [] }
        }
        guard time - start.time >= pressDelay(on: start.zone) else { return [] }
        guard !isTyping(), let kind = kind(start.zone) else {
            state = .rejected
            return []
        }
        return begin(kind, start, touch, time)
    }

    private func pressDelay(on zone: Int) -> Double {
        // Der zweite Finger zum Scrollen setzt oft einen Augenblick später auf.
        if isInstant(zone) { return startLevel(zone) > 0 ? 0 : Self.actionDwell }
        return config.pressDelay
    }

    private mutating func advanceExpecting(
        _ start: Start, _ pressedAt: Double?, _ touches: [Touch], _ time: Double,
        _ modifierHeld: () -> Bool, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        guard touches.count == 1, let touch = touches.first, touch.id == start.id,
              distance(touch, start.origin) <= Self.sidewaysLimit, modifierHeld(), !isTyping()
        else {
            state = touches.isEmpty ? .idle : .rejected
            return [.clickDismissed]
        }
        guard pressedAt != nil || time - start.time <= Self.forgottenAfter else {
            state = waitsForSecondClick(start.zone) ? .waiting(start, pressedAt: nil) : .rejected
            return [.clickDismissed]
        }
        guard isPressed(touch, on: start.zone, wasPressed: pressedAt != nil) else {
            if pressedAt != nil { state = .expecting(start, pressedAt: nil) }
            return []
        }
        guard time - (pressedAt ?? time) >= (isInstant(start.zone) ? 0 : config.pressDelay) else {
            state = .expecting(start, pressedAt: pressedAt ?? time)
            return []
        }
        guard let kind = kind(start.zone) else {
            state = .rejected
            return [.clickDismissed]
        }
        return begin(kind, start, touch, time)
    }

    private func waitsForSecondClick(_ zone: Int) -> Bool {
        config.startsWithClick && config.grid.indices.contains(zone)
            && config.grid[zone].levels.count >= 2 && !isEmpty(zone, 2)
    }

    private mutating func advanceWaiting(
        _ start: Start, _ pressedAt: Double?, _ touches: [Touch], _ time: Double,
        _ modifierHeld: () -> Bool, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        guard touches.count == 1, let touch = touches.first, touch.id == start.id,
              distance(touch, start.origin) <= Self.sidewaysLimit, modifierHeld(), let kind = kind(start.zone)
        else {
            state = touches.isEmpty ? .idle : .rejected
            return []
        }
        guard level(of: start.zone, at: touch.pressure) >= 2 else {
            state = .waiting(start, pressedAt: nil)
            return []
        }
        guard !isTyping() else {
            state = .rejected
            return []
        }
        guard time - (pressedAt ?? time) >= pressDelay(on: start.zone) else {
            state = .waiting(start, pressedAt: pressedAt ?? time)
            return []
        }
        return begin(kind, start, touch, time)
    }

    private var emptyZone: Int? { config.browsePressure == nil ? nil : Self.emptyZone }

    /// An einer leeren Stelle: Erst wer drückt und still hält, bekommt alle Aktionen.
    private mutating func browse(
        _ start: Start, _ touch: Touch, _ time: Double, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        guard distance(touch, start.origin) <= Self.restTolerance else {
            state = .rejected
            return []
        }
        guard time - start.time >= Self.browseDuration else { return [] }
        guard !isTyping(), config.grid.contains(where: { $0.kind.isTarget }) else {
            state = .rejected
            return []
        }
        let rested = Start(id: start.id, zone: start.zone, origin: touch, time: time)
        landing.browses = true
        state = .action(rested, nil, landing, hasMoved: false, releasedAt: nil)
        return [.browseBegan]
    }

    /// Ab welcher Stufe hier eine Geste beginnt, 0 ist das Auflegen. Aktionen zeigen sich schon
    /// beim ersten Klick, auch wenn dort nichts liegt: Man sieht dann, was beim zweiten kommt.
    private func startLevel(_ zone: Int) -> Int {
        guard config.startsWithClick || isEmpty(zone, 0) else { return 0 }
        guard config.grid.indices.contains(zone), !config.grid[zone].levels.isEmpty else { return 1 }
        let waitsForStage = config.grid[zone].isInstant || !config.grid[zone].kind.isTarget
        return waitsForStage ? usedLevels(zone).first { $0 > 0 } ?? 1 : 1
    }

    private func usedLevels(_ zone: Int) -> [Int] {
        guard config.grid.indices.contains(zone) else { return [] }
        return (0...config.grid[zone].levels.count).filter { !isEmpty(zone, $0) }
    }

    private func isInstant(_ zone: Int) -> Bool {
        config.grid.indices.contains(zone) && config.grid[zone].isInstant
    }

    private func isEmpty(_ zone: Int, _ level: Int) -> Bool {
        config.grid.indices.contains(zone) && !config.grid[zone].levels.isEmpty
            && config.grid[zone].emptyLevels.contains(level)
    }

    private func isPressed(_ touch: Touch, on zone: Int, wasPressed: Bool = false) -> Bool {
        let minimum = config.grid.indices.contains(zone)
            ? config.grid[zone].minimumPressure : config.browsePressure ?? 0
        let factor = wasPressed ? Self.pressureHysteresis : 1
        guard zone != Self.emptyZone else { return touch.pressure >= minimum * factor }
        let level = startLevel(zone)
        let levels = config.grid.indices.contains(zone) ? config.grid[zone].levels : []
        let click = level == 0 ? 0 : levels.indices.contains(level - 1) ? levels[level - 1] : 1
        return touch.pressure >= max(minimum, click) * factor
            && touch.weight >= config.minimumWeight * factor
    }

    /// Wartet, bis der Finger lange genug still liegt.
    private mutating func rest(
        _ start: Start, _ touch: Touch, _ time: Double,
        _ isBusy: () -> Bool, _ isTyping: () -> Bool
    ) -> [GestureEvent] {
        guard distance(touch, start.origin) <= Self.restTolerance else {
            state = .rejected
            return []
        }
        guard time - start.time >= restDuration(in: start.zone) else { return [] }
        // Auf Feldern mit Stufen gehört festes Drücken dazu, und das klickt.
        let hasLevels = config.grid.indices.contains(start.zone) && !config.grid[start.zone].levels.isEmpty
        let allowsClick = hasLevels || config.allowsClicks && kind(start.zone)?.isTarget == true
        guard !(allowsClick ? isTyping() : isBusy()), let kind = kind(start.zone) else {
            state = .rejected
            return []
        }
        return begin(kind, start, touch, time)
    }

    private mutating func begin(
        _ kind: GridZone.Kind, _ start: Start, _ touch: Touch, _ time: Double
    ) -> [GestureEvent] {
        // Ab hier zählt die Bewegung, nicht ab dem Aufsetzen.
        let rested = Start(id: start.id, zone: start.zone, origin: touch, time: time)
        let first = startLevel(start.zone)
        let isInstant = isInstant(start.zone)
        if kind == .action {
            // Liegt auf dem Feld noch mehr, wartet die festeste Stufe in `advanceAction`.
            let isOnly = usedLevels(start.zone).filter { $0 >= first }.count <= 1
            if isInstant, isOnly || config.grid[start.zone].levels.isEmpty {
                state = .triggered
                return [.actionTriggered(start.zone, level: first)]
            }
            landing.floor = first
            state = .action(rested, start.zone, landing, hasMoved: false, releasedAt: nil)
            return [.actionBegan(start.zone)]
        }
        if kind == .chooser {
            state = .choosing(rested, nil, hasMoved: false)
            return [.chooserBegan]
        }
        guard first > 0 || isInstant else {
            state = .armed(rested)
            return [.armed]
        }
        if case .slider(let function, let isHorizontal) = kind {
            state = .slider(
                rested, isHorizontal: isHorizontal, function, base: nil, travel: 0, isPressed: first > 0)
            return [.sliderBegan(function)]
        }
        state = .timer(rested, TimerDial(), last: touch, releasedAt: nil)
        return [.timerBegan]
    }

    private func restDuration(in zone: Int) -> Double {
        guard config.activation == .rest else { return Self.keyRestDuration }
        return config.restDuration
    }

    /// Der Klick, der die Geste beginnen sollte, führt zu keiner.
    private var dismissal: [GestureEvent] { config.startsWithClick ? [.clickDismissed] : [] }

    private mutating func advanceArmed(
        _ start: Start, _ touches: [Touch], _ time: Double,
        _ modifierHeld: () -> Bool, _ isBusy: () -> Bool
    ) -> [GestureEvent] {
        guard touches.count == 1, let touch = touches.first, touch.id == start.id, modifierHeld() else {
            state = touches.isEmpty ? .idle : .rejected
            return dismissal
        }
        if isInner(start.zone), time - start.time > Self.forgottenAfter {
            state = .rejected
            return dismissal
        }
        guard distance(touch, start.origin) >= Self.sliderDeadZone else { return [] }
        // Mit gedrückter Maustaste wird gezogen, das ist keine Geste. Außer der Klick hat
        // sie gerade begonnen.
        guard config.startsWithClick || !isBusy() else {
            state = .rejected
            return []
        }
        switch kind(start.zone) {
        case .slider(let function, let isHorizontal)?:
            return startSlider(start, function, isHorizontal, touch)
        case .timer?:
            state = .timer(start, TimerDial(), last: touch, releasedAt: nil)
            return [.timerBegan]
        case .action?, .chooser?, nil:
            state = .rejected
            return []
        }
    }

    private mutating func startSlider(
        _ start: Start, _ function: SliderFunction, _ isHorizontal: Bool, _ touch: Touch
    ) -> [GestureEvent] {
        let dx = (touch.x - start.origin.x) * size.width
        let dy = (touch.y - start.origin.y) * size.height
        let along = abs(isHorizontal ? dx : dy)
        let across = abs(isHorizontal ? dy : dx)
        if across > Self.sidewaysLimit, across > along {
            state = .rejected
            return dismissal
        }
        guard along >= Self.sliderDeadZone else { return [] }
        // Ab hier zählt der Weg, damit der Wert beim Start nicht springt.
        state = .slider(
            start, isHorizontal: isHorizontal, function,
            base: travel(of: touch, from: start, isHorizontal), travel: 0, isPressed: false)
        return [.sliderBegan(function)]
    }

    private mutating func advanceAction(
        _ start: Start, _ target: Int?, _ press: Press, _ hasMoved: Bool, _ releasedAt: Double?,
        _ touches: [Touch], _ time: Double, _ modifierHeld: () -> Bool
    ) -> [GestureEvent] {
        guard touches.count == 1, let touch = touches.first, touch.id == start.id else {
            state = touches.isEmpty ? .idle : .rejected
            // Ein zweiter Finger bricht ab.
            let isLate = releasedAt.map { time - $0 > Self.releaseGrace } ?? false
            guard touches.isEmpty, !isLate, let target else { return [.actionCancelled] }
            // Direkt nach dem Beginn abgehoben: Die Stufe ist noch nicht gemeldet.
            let level = press.browses || press.hasLevel && config.pressDelay > 0 ? press.level : self.level(of: target, at: press.pressure, floor: press.floor)
            return (level == press.level ? [] : [.actionPressed(level: level)])
                + [isEmpty(target, level) ? .actionCancelled : .actionCommitted(target)]
        }
        if !modifierHeld() {
            // Auswahl einfrieren: Hebt der Finger gleich ab, zählt sie noch.
            let released = releasedAt ?? time
            if time - released > Self.releaseGrace {
                state = .rejected
                return [.actionCancelled]
            }
            state = .action(start, target, press, hasMoved: hasMoved, releasedAt: released)
            return []
        }
        // Ohne Taste gilt ein liegen gebliebener Finger als abgelegt und löst nichts aus.
        // Wer alle Aktionen vor sich hat, braucht länger.
        let patience = press.browses ? Self.chooserForgottenAfter : Self.forgottenAfter
        if config.activation == .rest, !hasMoved, press.heldSince == nil, time - start.time > patience {
            state = .rejected
            return [.actionCancelled]
        }
        var (start, press) = (start, press)
        press.add(touch.pressure, at: time)
        let moved = hasMoved || distance(touch, start.origin) >= Self.choosingDistance
        let next: Int?
        let level: Int
        var reached = 0
        if press.browses {
            let pressure = press.pressure
            let reached = config.grid.indices.reduce(0) { max($0, self.level(of: $1, at: pressure)) }
            let settled = settle(reached, &start, &press, time)
            level = settled
            next = moved ? action(at: touch, current: target) {
                config.grid[$0].levels.count >= settled && !isEmpty($0, settled)
            } : nil
        } else {
            next = moved ? action(at: touch, current: target) { _ in true } : target
            reached = next.map { self.level(of: $0, at: press.pressure, floor: press.floor) } ?? 0
            // Auf einem anderen Feld gilt gleich, was dort möglich ist.
            if next != target { press.hasLevel = false }
            level = settle(reached, &start, &press, time)
        }
        var events: [GestureEvent] = next == target ? [] : [.actionChanged(next)]
        if let begun = wait(on: next == nil && moved ? zone(at: touch) : nil, start, touch, time, &press, &events) {
            return begun
        }
        if !press.browses, let next, reached > press.level, isInstant(next), reached == usedLevels(next).last {
            state = .triggered
            return events + [.actionTriggered(next, level: reached)]
        }
        if level != press.level {
            events.append(.actionPressed(level: level))
            press.level = level
            // Wer den Druck ändert, hat den Finger nicht bloß abgelegt.
            start.time = time
        }
        // Ein bloß aufgelegter Finger zählt nicht als Halten, sonst löste eine ruhende
        // Hand etwas aus.
        let isDeliberate = config.activation == .key || moved || level > 0
        let duration = isDeliberate ? next.flatMap { isEmpty($0, level) ? nil : config.grid[$0].holdDuration } : nil
        let wasHolding = press.heldSince != nil
        if let duration, let next {
            if !wasHolding || !events.isEmpty {
                press.heldSince = time
                events.append(.actionHolding(duration))
            } else if let since = press.heldSince, time - since >= duration {
                state = .rejected
                return [.actionCommitted(next)]
            }
        } else if wasHolding {
            press.heldSince = nil
            events.append(.actionHolding(nil))
        }
        state = .action(start, next, press, hasMoved: moved, releasedAt: nil)
        return events
    }

    /// Eine andere Stufe gilt erst, wenn man sie so lange drückt, wie `pressDelay` angibt.
    private func settle(_ level: Int, _ start: inout Start, _ press: inout Press, _ time: Double) -> Int {
        guard press.hasLevel, level != press.level, config.pressDelay > 0 else {
            press.hasLevel = true
            press.change = nil
            return level
        }
        if press.change?.level != level {
            // Leichter gedrückt hat man schon länger, siehe `Press.pressure`.
            press.change = (level, level < press.level ? time - Self.liftDuration : time)
            start.time = time
        }
        guard let change = press.change, time - change.since >= config.pressDelay else { return press.level }
        press.change = nil
        return level
    }

    /// Wer auf einem Regler, dem Timer oder einem Feld ohne passende Stufe liegen bleibt, meint
    /// es. Gibt die Ereignisse zurück, wenn damit eine andere Geste beginnt.
    private mutating func wait(
        on zone: Int?, _ start: Start, _ touch: Touch, _ time: Double,
        _ press: inout Press, _ events: inout [GestureEvent]
    ) -> [GestureEvent]? {
        guard let zone else {
            if press.pending?.isReported == true { events.append(.actionPending(nil)) }
            press.pending = nil
            return nil
        }
        guard var pending = press.pending, pending.zone == zone,
              distance(touch, pending.touch) <= Self.restTolerance
        else {
            if press.pending?.isReported == true { events.append(.actionPending(nil)) }
            press.pending = Pending(zone: zone, touch: touch, time: time)
            return nil
        }
        let waited = time - pending.time
        if waited >= Self.pendingDelay, !pending.isReported {
            pending.isReported = true
            events.append(.actionPending(zone))
        }
        press.pending = pending
        guard waited >= config.pendingDuration else { return nil }
        let begun = Start(id: start.id, zone: zone, origin: touch, time: time)
        switch kind(zone) {
        case .slider(let function, let isHorizontal)?:
            state = .slider(
                begun, isHorizontal: isHorizontal, function, base: 0, travel: 0, isPressed: false)
            return events + [.sliderBegan(function)]
        case .timer?:
            state = .timer(begun, TimerDial(), last: touch, releasedAt: nil)
            return events + [.timerBegan]
        case .action?, .chooser?, nil:
            state = .rejected
            // Hier gilt die nächstniedrigere Stufe mit einer Aktion, sonst die erste überhaupt.
            let highest = self.level(of: zone, at: press.pressure)
            let used = (0...config.grid[zone].levels.count).filter { !isEmpty(zone, $0) }
            let level = used.last { $0 <= highest } ?? used.first ?? highest
            return events + (level == press.level ? [] : [.actionPressed(level: level)]) + [.actionCommitted(zone)]
        }
    }

    private func level(of zone: Int, at pressure: Double, floor: Int = 0) -> Int {
        guard config.grid.indices.contains(zone) else { return 0 }
        let level = config.grid[zone].levels.prefix { pressure >= $0 }.count
        // Die erste Stufe bleibt dann aus, auch wenn der Druck unterwegs nachlässt.
        if config.startsWithClick { return max(level, min(floor, config.grid[zone].levels.count), 1) }
        return min(max(level, floor), config.grid[zone].levels.count)
    }

    private func action(at touch: Touch, current: Int?, where isAllowed: (Int) -> Bool) -> Int? {
        // Das aktuelle Feld hält etwas länger fest, sonst flackert es an den Grenzen.
        if let current, config.grid.indices.contains(current), isAllowed(current),
           config.grid[current].contains(touch, marginX: 1.5 / size.width, marginY: 1.5 / size.height) {
            return current
        }
        return config.grid.indices.first {
            config.grid[$0].kind.isTarget && config.grid[$0].contains(touch) && isAllowed($0)
        }
    }

    /// Die Taste darf man hier loslassen: Die Auswahl ist ja schon zu sehen.
    private mutating func advanceChoosing(
        _ start: Start, _ index: Int?, _ hasMoved: Bool, _ touches: [Touch], _ time: Double
    ) -> [GestureEvent] {
        guard touches.count == 1, let touch = touches.first, touch.id == start.id else {
            state = touches.isEmpty ? .idle : .rejected
            guard touches.isEmpty else { return [.chooserCancelled] }
            guard hasMoved else { return [.chooserOpened] }
            return [index.map { .chooserCommitted($0) } ?? .chooserCancelled]
        }
        guard hasMoved || time - start.time <= Self.chooserForgottenAfter else {
            state = .rejected
            return [.chooserCancelled]
        }
        // Beim Öffnen liegt der Finger schon über irgendeinem Eintrag, das zählt noch nicht.
        guard hasMoved || distance(touch, start.origin) >= Self.choosingDistance else { return [] }
        let next = config.choices.index(at: touch, current: index, size: size)
        state = .choosing(start, next, hasMoved: true)
        return next == index ? [] : [.chooserChanged(next)]
    }

    private mutating func advanceTimer(
        _ start: Start, _ dial: TimerDial, _ last: Touch, _ releasedAt: Double?,
        _ touches: [Touch], _ time: Double, _ modifierHeld: () -> Bool
    ) -> [GestureEvent] {
        guard touches.count == 1, let touch = touches.first, touch.id == start.id else {
            state = touches.isEmpty ? .idle : .rejected
            // Ein zweiter Finger bricht ab, ebenso eine Dauer von null.
            let isLate = releasedAt.map { time - $0 > Self.releaseGrace } ?? false
            guard touches.isEmpty, !isLate, dial.hours + dial.minutes > 0 else {
                return [.timerCancelled]
            }
            return [.timerCommitted(hours: dial.hours, minutes: dial.minutes)]
        }
        if !modifierHeld() {
            let released = releasedAt ?? time
            if time - released > Self.releaseGrace {
                state = .rejected
                return [.timerCancelled]
            }
            state = .timer(start, dial, last: touch, releasedAt: released)
            return []
        }

        var next = dial
        let changed = next.move(
            right: (touch.x - last.x) * size.width * config.sensitivity,
            up: (touch.y - last.y) * size.height * config.sensitivity)
        state = .timer(start, next, last: touch, releasedAt: nil)
        return changed ? [.timerChanged(hours: next.hours, minutes: next.minutes)] : []
    }

    /// Der Finger der Geste. Ohne Taste beendet jeder weitere Finger sie.
    private func activeTouch(of start: Start, in touches: [Touch]) -> Touch? {
        guard config.activation == .key || touches.count == 1 else { return nil }
        return touches.first { $0.id == start.id }
    }

    // MARK: - Geometrie

    /// Abstand in Millimetern.
    private func distance(_ a: Touch, _ b: Touch) -> Double {
        hypot((a.x - b.x) * size.width, (a.y - b.y) * size.height)
    }

    private func travel(of touch: Touch, from start: Start, _ isHorizontal: Bool) -> Double {
        let delta = isHorizontal ? touch.x - start.origin.x : touch.y - start.origin.y
        // 80 % der Kantenlänge reichen für den ganzen Bereich.
        return delta / 0.8 * config.sensitivity
    }
}
