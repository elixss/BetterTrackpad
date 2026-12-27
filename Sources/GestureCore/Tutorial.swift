/// Eine Übung im Tutorial: ein Feld und was es tut.
public struct TutorialLesson: Hashable, Sendable {
    public enum Goal: Hashable, Sendable {
        case slider(SliderFunction, isHorizontal: Bool)
        case action
        case timer
    }

    /// Index in `EngineConfig.grid`.
    public let zone: Int
    public let goal: Goal

    public init(zone: Int, goal: Goal) {
        self.zone = zone
        self.goal = goal
    }

    /// Jede Art von Feld kommt einmal dran, Aktionen zuerst: Sie sind das Häufigste.
    public static func all(for grid: [GridZone]) -> [TutorialLesson] {
        func lesson(_ find: (GridZone.Kind) -> Goal?) -> TutorialLesson? {
            for (index, zone) in grid.enumerated() {
                if let goal = find(zone.kind) { return TutorialLesson(zone: index, goal: goal) }
            }
            return nil
        }
        // Zum Üben zuerst ein Feld, das schon beim Auflegen etwas tut.
        let easy = grid.firstIndex { $0.kind == .action && !$0.emptyLevels.contains(0) }
        let action = easy.map { TutorialLesson(zone: $0, goal: .action) } ?? lesson { $0 == .action ? .action : nil }
        let sliders = SliderFunction.allCases.map { wanted in
            lesson {
                guard case .slider(wanted, let isHorizontal) = $0 else { return nil }
                return .slider(wanted, isHorizontal: isHorizontal)
            }
        }
        let timer = lesson { $0 == .timer ? .timer : nil }
        return ([action] + sliders + [timer]).compactMap { $0 }
    }
}

/// Verfolgt anhand der echten Gesten-Ereignisse, wie weit eine Übung ist.
public struct TutorialProgress: Equatable, Sendable {
    public enum Phase: Int, Comparable, Sendable {
        case waiting
        /// Die Geste hat begonnen.
        case started
        /// Weit genug bewegt; jetzt fehlt nur noch das Loslassen.
        case moved
        case done

        public static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Mistake: Equatable, Sendable {
        case otherZone
        /// Zu früh losgelassen, nichts gewählt oder abgebrochen.
        case incomplete
    }

    /// Weg, ab dem eine Reglerbewegung als geübt gilt.
    static let requiredTravel = 0.1

    public let lesson: TutorialLesson
    public private(set) var phase = Phase.waiting
    public private(set) var mistake: Mistake?

    public init(lesson: TutorialLesson) {
        self.lesson = lesson
    }

    public mutating func process(_ event: GestureEvent) {
        guard phase != .done else { return }
        switch event {
        case .armed:
            begin(isTarget: true)
        case .sliderBegan(let function):
            begin(isTarget: isTarget(function))
        case .sliderChanged(let function, let travel):
            if isTarget(function), abs(travel) >= Self.requiredTravel { phase = .moved }
        case .sliderEnded(let function, _):
            if isTarget(function) { end(isComplete: phase == .moved) }
        case .actionBegan(let zone):
            begin(isTarget: isTarget(zone))
            choose(isTarget(zone), hasChoice: true)
        case .actionChanged(let zone):
            choose(lesson.goal == .action, hasChoice: zone == lesson.zone)
        case .actionCommitted(let zone):
            guard lesson.goal == .action else { return }
            end(isComplete: isTarget(zone))
            if !isTarget(zone) { mistake = .otherZone }
        case .actionTriggered(let zone, _):
            guard lesson.goal == .action else { return }
            end(isComplete: isTarget(zone))
            if !isTarget(zone) { mistake = .otherZone }
        case .actionCancelled:
            if lesson.goal == .action { end(isComplete: false) }
        case .chooserBegan, .browseBegan:
            // Beides kommt im Tutorial nicht vor.
            begin(isTarget: false)
        case .clickExpected, .clickDismissed, .actionReleased, .actionPressed, .actionHolding, .actionPending, .chooserChanged, .chooserCommitted, .chooserOpened, .chooserCancelled:
            break
        case .timerBegan:
            begin(isTarget: lesson.goal == .timer)
        case .timerChanged(let hours, let minutes):
            choose(lesson.goal == .timer, hasChoice: hours + minutes > 0)
        case .timerCommitted:
            if lesson.goal == .timer { end(isComplete: true) }
        case .timerCancelled:
            if lesson.goal == .timer { end(isComplete: false) }
        }
    }

    /// Alle Finger sind weg. Nach `armed` meldet die Erkennung ein bloßes Abheben nicht.
    public mutating func touchesEnded() {
        if phase == .started || phase == .moved { end(isComplete: false) }
    }

    private func isTarget(_ zone: Int) -> Bool { lesson.goal == .action && zone == lesson.zone }

    private func isTarget(_ function: SliderFunction) -> Bool {
        if case .slider(function, _) = lesson.goal { return true }
        return false
    }

    private mutating func begin(isTarget: Bool) {
        phase = isTarget ? .started : .waiting
        mistake = isTarget ? nil : .otherZone
    }

    private mutating func choose(_ isTarget: Bool, hasChoice: Bool) {
        if isTarget { phase = hasChoice ? .moved : .started }
    }

    private mutating func end(isComplete: Bool) {
        phase = isComplete ? .done : .waiting
        mistake = isComplete ? nil : .incomplete
    }
}
