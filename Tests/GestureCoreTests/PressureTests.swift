import XCTest
@testable import GestureCore

final class PressureTests: XCTestCase {
    private var time = 0.0

    private func engine(_ activation: Activation, _ pressure: Double = 40, levels: [Double] = []) -> GestureEngine {
        time = 0
        let grid = [
            GridZone(x: 0...0.2, y: 0.8...1, kind: .action, minimumPressure: pressure, levels: levels),
            GridZone(
                x: 0.9...1, y: 0...1, kind: .slider(.volume, isHorizontal: false), minimumPressure: pressure),
            // Eigener Druckpunkt
            GridZone(x: 0.2...0.4, y: 0.8...1, kind: .action, minimumPressure: 0, levels: levels),
        ]
        return GestureEngine(config: EngineConfig(grid: grid, activation: activation, restDuration: 0.3))
    }

    /// Hält den Finger in Schritten von 10 ms mit gleichem Druck.
    private func hold(
        _ engine: inout GestureEngine, _ pressure: Double, for duration: Double,
        x: Double = 0.1, y: Double = 0.9, busy: Bool = false
    ) -> [GestureEvent] {
        (0..<Int((duration * 100).rounded())).flatMap { _ in
            time += 0.01
            return engine.process(
                touches: [Touch(id: 1, x: x, y: y, pressure: pressure)], time: time,
                modifierHeld: { true }, isBusy: { busy })
        }
    }

    func testLightTouchStartsNothing() {
        for activation in Activation.allCases {
            var engine = engine(activation)
            XCTAssertEqual(hold(&engine, 39, for: 3), [], "\(activation)")
            XCTAssertEqual(engine.process(touches: [], time: time + 0.01, modifierHeld: { true }), [])
        }
    }

    func testPressStartsInBothModes() {
        for activation in Activation.allCases {
            var engine = engine(activation)
            XCTAssertEqual(hold(&engine, 10, for: 0.5), [])
            XCTAssertEqual(hold(&engine, 45, for: 0.4), [.actionBegan(0)], "\(activation)")
        }
    }

    func testRestDurationCountsFromPress() {
        var engine = engine(.rest)
        _ = hold(&engine, 10, for: 0.5)
        XCTAssertEqual(hold(&engine, 45, for: 0.28), [])
        XCTAssertEqual(hold(&engine, 45, for: 0.05), [.actionBegan(0)])
    }

    func testShortBumpsDoNotAddUp() {
        var engine = engine(.rest)
        for _ in 0..<6 {
            XCTAssertEqual(hold(&engine, 60, for: 0.1), [])
            XCTAssertEqual(hold(&engine, 5, for: 0.1), [])
        }
    }

    func testSlightlyUnsteadyPressStillCounts() {
        var engine = engine(.rest)
        XCTAssertEqual(hold(&engine, 42, for: 0.15), [])
        XCTAssertEqual(hold(&engine, 30, for: 0.2), [.actionBegan(0)])
    }

    /// Eine abgelegte Hand, die erst später fester drückt.
    func testRestingHandIsIgnoredUntilLifted() {
        for activation in Activation.allCases {
            var engine = engine(activation)
            _ = hold(&engine, 8, for: 2)
            XCTAssertEqual(hold(&engine, 90, for: 1), [], "\(activation)")
            _ = engine.process(touches: [], time: time + 0.01, modifierHeld: { true })
            time += 0.01
            XCTAssertEqual(hold(&engine, 90, for: 0.4), [.actionBegan(0)], "\(activation)")
        }
    }

    func testPressWhileTypingIsIgnored() {
        var engine = engine(.rest)
        XCTAssertEqual(hold(&engine, 60, for: 1, busy: true), [])
    }

    func testPressAfterSlidingAwayIsIgnored() {
        var engine = engine(.key)
        _ = hold(&engine, 5, for: 0.1)
        _ = hold(&engine, 5, for: 0.1, x: 0.5, y: 0.5)
        XCTAssertEqual(hold(&engine, 90, for: 0.5, x: 0.5, y: 0.5), [])
    }

    func testPressureMayDropOnceStarted() {
        var engine = engine(.rest)
        XCTAssertEqual(hold(&engine, 50, for: 0.4, x: 0.95, y: 0.3), [.armed])
        XCTAssertEqual(hold(&engine, 3, for: 0.01, x: 0.95, y: 0.35), [.sliderBegan(.volume)])
        guard case .sliderChanged(.volume, let travel)? = hold(&engine, 3, for: 0.01, x: 0.95, y: 0.55).first
        else { return XCTFail("Kein Wert") }
        XCTAssertEqual(travel, 0.25, accuracy: 0.001)
    }

    func testZeroMeansTouchIsEnough() {
        for activation in Activation.allCases {
            var engine = engine(activation, 0)
            XCTAssertEqual(hold(&engine, 0, for: 0.4), [.actionBegan(0)], "\(activation)")
        }
    }

    func testEachZoneHasItsOwnPressure() {
        var engine = engine(.key)
        XCTAssertEqual(hold(&engine, 5, for: 0.2), [])
        lift(&engine)
        XCTAssertEqual(hold(&engine, 5, for: 0.2, x: 0.3), [.actionBegan(2)])
    }

    // MARK: - Stufen

    @discardableResult
    private func lift(_ engine: inout GestureEngine) -> [GestureEvent] {
        time += 0.01
        return engine.process(touches: [], time: time, modifierHeld: { true })
    }

    func testHarderPressReachesNextLevelAndSurvivesLifting() {
        for activation in Activation.allCases {
            var engine = engine(activation, levels: [80, 130])
            XCTAssertEqual(hold(&engine, 50, for: 0.4), [.actionBegan(0)], "\(activation)")
            XCTAssertEqual(hold(&engine, 79, for: 0.1), [])
            XCTAssertEqual(hold(&engine, 90, for: 0.1), [.actionPressed(level: 1)])
            XCTAssertEqual(hold(&engine, 140, for: 0.1), [.actionPressed(level: 2)])
            // Beim Abheben sinkt der Druck wieder.
            XCTAssertEqual(hold(&engine, 100, for: 0.1) + hold(&engine, 10, for: 0.1), [])
            XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
        }
    }

    /// Klickstufen statt Gramm: 0 aufgelegt, 1 erster Klick, 2 zweiter.
    func testClickStages() {
        for activation in Activation.allCases {
            var engine = engine(activation, 0, levels: [1, 2])
            XCTAssertEqual(hold(&engine, 0, for: 0.4), [.actionBegan(0)], "\(activation)")
            XCTAssertEqual(hold(&engine, 1, for: 0.1, busy: true), [.actionPressed(level: 1)])
            XCTAssertEqual(hold(&engine, 2, for: 0.1, busy: true), [.actionPressed(level: 2)])
            XCTAssertEqual(hold(&engine, 1, for: 0.05) + hold(&engine, 0, for: 0.05), [])
            XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
            // Gleich durchgedrückt.
            XCTAssertEqual(hold(&engine, 1, for: 0.4, busy: true), [.actionBegan(0), .actionPressed(level: 1)])
            lift(&engine)
        }
        // Ohne weitere Aktionen bleibt ein Klick ein Klick.
        var plain = engine(.rest, 0)
        XCTAssertEqual(hold(&plain, 1, for: 1, busy: true), [])
    }

    /// Sofort ganz durchgedrückt und beim Beginn der Geste schon wieder am Abheben.
    func testHardPressRightAwayKeepsItsLevel() {
        var engine = engine(.rest, 0, levels: [1, 2])
        _ = hold(&engine, 2, for: 0.2)
        XCTAssertEqual(hold(&engine, 0, for: 0.11), [.actionBegan(0)])
        XCTAssertEqual(lift(&engine), [.actionPressed(level: 2), .actionCommitted(0)])
        // Der nächste Finger beginnt wieder bei null.
        XCTAssertEqual(hold(&engine, 0, for: 0.4) + lift(&engine), [.actionBegan(0), .actionCommitted(0)])
    }

    // MARK: - Klickstufe schätzen

    private func stages(
        _ estimator: inout ClickStageEstimator, _ weight: Double, for duration: Double, clicked: Bool = true
    ) -> [Int] {
        (0..<Int((duration * 100).rounded())).map { _ in
            time += 0.01
            return estimator.stage(isClicked: clicked, weight: weight, time: time)
        }
    }

    func testUnreportedSecondClickCountsByWeight() {
        var estimator = ClickStageEstimator()
        XCTAssertEqual(stages(&estimator, 280, for: 0.1).last, 1, "Fester als der erste Klick, aber noch nicht der zweite")
        XCTAssertEqual(stages(&estimator, 400, for: 0.02).last, 1, "Kurzer Ausschlag beim Aufsetzen")
        XCTAssertEqual(stages(&estimator, 400, for: 0.05).last, 2)
        XCTAssertEqual(stages(&estimator, 230, for: 0.05).last, 2, "Endet erst bei 215 g")
        XCTAssertEqual(stages(&estimator, 200, for: 0.05).last, 1)
        XCTAssertEqual(stages(&estimator, 400, for: 0.1, clicked: false).last, 0)
        // Von einer anderen App ist nur der erste Klick bekannt.
        _ = stages(&estimator, 400, for: 0.01)
        estimator.report(1, isOwned: false)
        XCTAssertEqual(stages(&estimator, 400, for: 0.05).last, 2)
    }

    func testOnlyReportedStagesCountWhenComplete() {
        var estimator = ClickStageEstimator()
        for _ in 0..<12 {
            _ = stages(&estimator, 125, for: 0.05)
            estimator.report(1, isOwned: true)
            XCTAssertEqual(stages(&estimator, 500, for: 0.2).last, 1, "Ohne Meldung kein zweiter Klick")
            _ = stages(&estimator, 260, for: 0.05)
            estimator.report(2, isOwned: true)
            XCTAssertEqual(stages(&estimator, 230, for: 0.05).last, 2)
            _ = stages(&estimator, 0, for: 0.02, clicked: false)
        }
        XCTAssertEqual(estimator.deepClick, 260, accuracy: 2)
        XCTAssertEqual(stages(&estimator, 270, for: 0.05).last, 2, "Jetzt auch ohne Meldung")
        XCTAssertEqual(ClickStageEstimator(deepClick: 0).deepClick, ClickStageEstimator.typicalDeepClick)
    }

    // MARK: - Leere Stufen

    func testOnlySecondClick() {
        for activation in Activation.allCases {
            var engine = engine(activation, 0, levels: [1, 2])
            engine.config.grid[0].emptyLevels = [0, 1]
            XCTAssertEqual(hold(&engine, 0, for: 3), [.clickExpected, .clickDismissed], "\(activation)")
            lift(&engine)
            // Nur der erste Klick: nichts.
            _ = hold(&engine, 0, for: 0.5)
            XCTAssertEqual(hold(&engine, 1, for: 0.1, busy: true), [.actionBegan(0), .actionPressed(level: 1)])
            XCTAssertEqual(lift(&engine), [.actionCancelled])
            _ = hold(&engine, 0, for: 0.5)
            _ = hold(&engine, 1, for: 0.1, busy: true)
            XCTAssertEqual(hold(&engine, 2, for: 0.1, busy: true), [.actionPressed(level: 2)])
            XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
            // Andere Felder beginnen weiter beim Auflegen.
            XCTAssertEqual(hold(&engine, 0, for: 0.4, x: 0.3) + lift(&engine), [.actionBegan(2), .actionCommitted(2)])
        }
    }

    func testOnlyFirstClickSurvivesLifting() {
        var engine = engine(.rest, 0, levels: [1])
        engine.config.grid[0].emptyLevels = [0]
        _ = hold(&engine, 0, for: 0.5)
        _ = hold(&engine, 1, for: 0.1, busy: true)
        XCTAssertEqual(hold(&engine, 0, for: 0.5) + lift(&engine), [.actionCommitted(0)])
    }

    func testWithoutFirstClick() {
        var engine = engine(.rest, 0, levels: [1, 2])
        engine.config.grid[0].emptyLevels = [1]
        engine.config.grid[0].holdDuration = 1
        XCTAssertEqual(hold(&engine, 0, for: 0.4) + lift(&engine), [.actionBegan(0), .actionCommitted(0)])
        _ = hold(&engine, 0, for: 0.4)
        XCTAssertEqual(hold(&engine, 1, for: 1.2), [.actionPressed(level: 1)], "Halten löst nichts aus")
        XCTAssertEqual(hold(&engine, 2, for: 0.1), [.actionPressed(level: 2), .actionHolding(1)])
        XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
    }

    func testBrowsingSkipsEmptyLevels() {
        var engine = engine(.rest, 0, levels: [1, 2])
        engine.config.grid[0].emptyLevels = [0, 1]
        engine.config.browsePressure = 1
        engine.config.pendingDuration = 1
        XCTAssertEqual(hold(&engine, 1, for: 0.6, x: 0.5, y: 0.5), [.browseBegan, .actionPressed(level: 1)])
        XCTAssertEqual(hold(&engine, 1, for: 0.5), [.actionPending(0)], "Hier liegt nichts beim ersten Klick")
        XCTAssertEqual(hold(&engine, 1, for: 0.6), [.actionPressed(level: 2), .actionCommitted(0)])
    }

    private func holdable(_ activation: Activation) -> GestureEngine {
        var engine = engine(activation, 0, levels: [1])
        engine.config.grid[0].holdDuration = 3
        engine.config.grid[2].holdDuration = 1
        return engine
    }

    func testHoldingRunsActionOnce() {
        for activation in Activation.allCases {
            var engine = holdable(activation)
            _ = hold(&engine, 0, for: 0.4)
            XCTAssertEqual(hold(&engine, 1, for: 2.9), [.actionPressed(level: 1), .actionHolding(3)], "\(activation)")
            XCTAssertEqual(hold(&engine, 1, for: 3), [.actionCommitted(0)])
            XCTAssertFalse(engine.isActive)
            XCTAssertEqual(lift(&engine), [])
        }
    }

    func testChangingLevelOrFieldRestartsHolding() {
        var engine = holdable(.key)
        XCTAssertEqual(hold(&engine, 0, for: 2.9), [.actionBegan(0), .actionHolding(3)])
        XCTAssertEqual(hold(&engine, 1, for: 2.9), [.actionPressed(level: 1), .actionHolding(3)])
        XCTAssertEqual(hold(&engine, 1, for: 0.9, x: 0.3), [.actionChanged(2), .actionHolding(1)])
        XCTAssertEqual(hold(&engine, 1, for: 0.2, x: 0.3), [.actionCommitted(2)])
    }

    func testRestingHandRunsNothingByHolding() {
        var engine = holdable(.rest)
        XCTAssertEqual(hold(&engine, 0, for: 6), [.actionBegan(0), .actionCancelled])
    }

    func testLeavingFieldStopsHolding() {
        var engine = holdable(.key)
        _ = hold(&engine, 0, for: 1)
        XCTAssertEqual(hold(&engine, 0, for: 4, x: 0.5, y: 0.5), [.actionChanged(nil), .actionHolding(nil)])
    }

    private func clickStart(_ activation: Activation, levels: [Double] = []) -> GestureEngine {
        var engine = engine(activation, 0, levels: levels)
        engine.config.startsWithClick = true
        return engine
    }

    func testRestingDoesNothingWhenClickStarts() {
        for activation in Activation.allCases {
            var engine = clickStart(activation, levels: [1, 2])
            XCTAssertEqual(hold(&engine, 0, for: 10), [.clickExpected, .clickDismissed], "\(activation)")
            // Eine liegende Hand, die später klickt, meint den Klick.
            XCTAssertEqual(hold(&engine, 1, for: 2), [])
        }
    }

    func testClickStartsAtOnceAfterResting() {
        for activation in Activation.allCases {
            var engine = clickStart(activation, levels: [1, 2])
            XCTAssertEqual(hold(&engine, 0, for: 0.5), [.clickExpected], "\(activation)")
            XCTAssertEqual(hold(&engine, 1, for: 0.02, busy: true), [.actionBegan(0), .actionPressed(level: 1)])
            XCTAssertEqual(hold(&engine, 2, for: 0.1, busy: true), [.actionPressed(level: 2)])
            // Leichter bis zum bloßen Aufliegen: Die erste Stufe bleibt aus.
            XCTAssertEqual(hold(&engine, 0, for: 0.5), [.actionPressed(level: 1)])
            XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
        }
    }

    func testQuickClickStaysNormalWhenClickStarts() {
        var engine = clickStart(.rest)
        XCTAssertEqual(hold(&engine, 0, for: 0.1) + hold(&engine, 1, for: 0.1, busy: true) + lift(&engine), [])
        // Gleich durchgedrückt und gehalten beginnt trotzdem.
        XCTAssertEqual(hold(&engine, 1, for: 0.4, busy: true), [.actionBegan(0), .actionPressed(level: 1)])
    }

    func testClickStartsSlider() {
        var engine = clickStart(.rest)
        XCTAssertEqual(hold(&engine, 0, for: 0.4, x: 0.95, y: 0.3), [.clickExpected])
        XCTAssertEqual(hold(&engine, 1, for: 0.05, x: 0.95, y: 0.3), [.armed])
        XCTAssertEqual(hold(&engine, 1, for: 0.01, x: 0.95, y: 0.35, busy: true), [.sliderBegan(.volume)])
        guard case .sliderEnded? = lift(&engine).first else { return XCTFail("Kein Ende") }
        // Geklickt, aber nicht geschoben.
        _ = hold(&engine, 0, for: 0.4, x: 0.95, y: 0.3)
        XCTAssertEqual(hold(&engine, 1, for: 0.05, x: 0.95, y: 0.3) + lift(&engine), [.armed, .clickDismissed])
    }

    func testSecondFingerOrTypingDismissesExpectedClick() {
        var engine = clickStart(.rest)
        _ = hold(&engine, 0, for: 0.5)
        XCTAssertEqual(engine.process(
            touches: [Touch(id: 1, x: 0.1, y: 0.9), Touch(id: 2, x: 0.5, y: 0.5)], time: time + 0.01,
            modifierHeld: { true }), [.clickDismissed])
        engine = clickStart(.rest)
        _ = hold(&engine, 0, for: 0.5)
        XCTAssertEqual(engine.process(
            touches: [Touch(id: 1, x: 0.1, y: 0.9)], time: time + 0.01,
            modifierHeld: { true }, isTyping: { true }), [.clickDismissed])
        engine = clickStart(.rest)
        _ = hold(&engine, 0, for: 0.5)
        XCTAssertEqual(engine.reset(), [.clickDismissed])
    }

    func testMinimumWeightKeepsClickStages() {
        var engine = engine(.rest, 0, levels: [1])
        engine.config.minimumWeight = 40
        func rest(_ weight: Double, stage: Double, for duration: Double) -> [GestureEvent] {
            (0..<Int(duration * 100)).flatMap { _ in
                time += 0.01
                return engine.process(
                    touches: [Touch(id: 1, x: 0.1, y: 0.9, pressure: stage, weight: weight)], time: time,
                    modifierHeld: { true })
            }
        }
        XCTAssertEqual(rest(20, stage: 0, for: 3), [])
        lift(&engine)
        XCTAssertEqual(rest(45, stage: 0, for: 0.4), [.actionBegan(0)])
        XCTAssertEqual(rest(120, stage: 1, for: 0.1), [.actionPressed(level: 1)])
    }

    func testLighterPressGoesBack() {
        var engine = engine(.key, levels: [80, 130])
        XCTAssertEqual(hold(&engine, 140, for: 0.2), [.actionBegan(0), .actionPressed(level: 2)])
        XCTAssertEqual(hold(&engine, 90, for: 0.4), [.actionPressed(level: 1)])
        XCTAssertEqual(hold(&engine, 20, for: 0.4), [.actionPressed(level: 0)])
        XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
    }

    func testLevelFollowsToOtherField() {
        var engine = engine(.key, levels: [80])
        XCTAssertEqual(hold(&engine, 90, for: 0.2), [.actionBegan(0), .actionPressed(level: 1)])
        XCTAssertEqual(hold(&engine, 90, for: 0.2, x: 0.3), [.actionChanged(2)])
        XCTAssertEqual(
            hold(&engine, 90, for: 0.1, x: 0.5, y: 0.5), [.actionChanged(nil), .actionPressed(level: 0)])
    }

    // MARK: - Leere Stelle

    private func browser(_ activation: Activation, levels: [Double] = [80]) -> GestureEngine {
        var engine = engine(activation, 0, levels: levels)
        engine.config.grid[2].levels = []
        engine.config.browsePressure = 40
        return engine
    }

    func testPressAndHoldOnEmptySpotShowsMatchingActions() {
        for activation in Activation.allCases {
            var engine = browser(activation)
            XCTAssertEqual(hold(&engine, 50, for: 0.6, x: 0.5, y: 0.5), [.browseBegan], "\(activation)")
            XCTAssertEqual(hold(&engine, 100, for: 0.1, x: 0.5, y: 0.5), [.actionPressed(level: 1)])
            // Feld 2 hat keine zweite Stufe, passt also nicht.
            XCTAssertEqual(hold(&engine, 100, for: 0.08, x: 0.3), [])
            XCTAssertEqual(
                hold(&engine, 20, for: 0.4, x: 0.3),
                [.actionPending(2), .actionChanged(2), .actionPending(nil), .actionPressed(level: 0)])
            XCTAssertEqual(hold(&engine, 100, for: 0.1, x: 0.3), [.actionChanged(nil), .actionPressed(level: 1)])
            XCTAssertEqual(hold(&engine, 100, for: 0.1), [.actionChanged(0)])
            XCTAssertEqual(hold(&engine, 15, for: 0.1), [])
            XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
        }
    }

    func testBrowsingUsesHighestLevelUntilEachPressurePeakExpires() {
        var engine = browser(.key)
        engine.config.grid[2].levels = [90, 150]
        func frame(_ time: Double, _ pressure: Double, x: Double) -> [GestureEvent] {
            engine.process(
                touches: [Touch(id: 1, x: x, y: 0.9, pressure: pressure)], time: time, modifierHeld: { true })
        }

        XCTAssertEqual(frame(0, 50, x: 0.5), [])
        XCTAssertEqual(frame(0.5, 50, x: 0.5), [.browseBegan])
        // Nur das letzte Feld hat eine zweite Stufe. Das erste ist jetzt nicht wählbar.
        XCTAssertEqual(frame(0.625, 150, x: 0.1), [.actionPressed(level: 2)])
        XCTAssertEqual(frame(0.75, 90, x: 0.3), [.actionChanged(2)])
        // Genau 250 ms nach dem jeweiligen Druck gilt er noch.
        XCTAssertEqual(frame(0.875, 45, x: 0.3), [])
        XCTAssertEqual(frame(0.9, 45, x: 0.3), [.actionPressed(level: 1)])
        XCTAssertEqual(frame(1, 45, x: 0.3), [])
        XCTAssertEqual(frame(1.01, 45, x: 0.3), [.actionPressed(level: 0)])
        XCTAssertEqual(engine.process(touches: [], time: 1.02, modifierHeld: { true }), [.actionCommitted(2)])
    }

    func testEmptySpotStaysNormalTrackpadOtherwise() {
        for activation in Activation.allCases {
            var engine = browser(activation)
            XCTAssertEqual(hold(&engine, 30, for: 3, x: 0.5, y: 0.5), [], "Nur aufgelegt")
            lift(&engine)
            XCTAssertEqual(hold(&engine, 90, for: 0.3, x: 0.5, y: 0.5) + lift(&engine), [], "Kurzer Klick")
            // Zeiger bewegen, dann klicken und halten.
            _ = hold(&engine, 10, for: 0.1, x: 0.5, y: 0.5)
            _ = hold(&engine, 10, for: 0.1, x: 0.6, y: 0.5)
            XCTAssertEqual(hold(&engine, 90, for: 1, x: 0.6, y: 0.5), [])
            lift(&engine)
            // Drücken und ziehen.
            _ = hold(&engine, 90, for: 0.2, x: 0.5, y: 0.5)
            XCTAssertEqual(hold(&engine, 90, for: 1, x: 0.55, y: 0.5), [])
            lift(&engine)
            engine.config.browsePressure = nil
            XCTAssertEqual(hold(&engine, 90, for: 1, x: 0.5, y: 0.5), [], "Ausgeschaltet")
        }
    }

    func testLiftingWithoutChoiceCancelsBrowsing() {
        var engine = browser(.rest)
        XCTAssertEqual(hold(&engine, 50, for: 2, x: 0.5, y: 0.5), [.browseBegan])
        XCTAssertEqual(lift(&engine), [.actionCancelled])
    }

    // MARK: - Auf anderen Feldern bleiben

    func testStayingOnSliderStartsIt() {
        for activation in Activation.allCases {
            var engine = engine(activation, 0)
            _ = hold(&engine, 0, for: 0.4)
            XCTAssertEqual(
                hold(&engine, 0, for: 1.9, x: 0.95, y: 0.5), [.actionChanged(nil), .actionPending(1)], "\(activation)")
            XCTAssertEqual(hold(&engine, 0, for: 0.12, x: 0.95, y: 0.5), [.sliderBegan(.volume)])
            // Der Wert springt nicht, erst der weitere Weg zählt.
            guard case .sliderChanged(.volume, let travel)? = hold(&engine, 0, for: 0.01, x: 0.95, y: 0.7).first
            else { return XCTFail("Kein Wert") }
            XCTAssertEqual(travel, 0.25, accuracy: 0.001)
            guard case .sliderEnded? = lift(&engine).first else { return XCTFail("Kein Ende") }
        }
    }

    func testPassingOverSliderShowsNothing() {
        var engine = engine(.key, 0)
        _ = hold(&engine, 0, for: 0.4)
        XCTAssertEqual(hold(&engine, 0, for: 0.08, x: 0.95, y: 0.5), [.actionChanged(nil)])
        XCTAssertEqual(hold(&engine, 0, for: 0.1), [.actionChanged(0)])
        // Zu früh abgehoben oder weitergeschoben.
        _ = hold(&engine, 0, for: 1, x: 0.95, y: 0.5)
        XCTAssertEqual(hold(&engine, 0, for: 0.05, x: 0.95, y: 0.7), [.actionPending(nil)])
        XCTAssertEqual(hold(&engine, 0, for: 1.9, x: 0.95, y: 0.7), [.actionPending(1)])
        XCTAssertEqual(lift(&engine), [.actionCancelled])
    }

    func testStayingOnFieldWithoutLevelRunsItsAction() {
        var engine = browser(.rest)
        engine.config.pendingDuration = 1
        _ = hold(&engine, 100, for: 0.7, x: 0.5, y: 0.5)
        XCTAssertEqual(hold(&engine, 100, for: 0.9, x: 0.3), [.actionPending(2)])
        XCTAssertEqual(hold(&engine, 100, for: 0.3, x: 0.3), [.actionPressed(level: 0), .actionCommitted(2)])
        XCTAssertFalse(engine.isActive)
        XCTAssertEqual(lift(&engine), [])
    }

    func testStayingOnTimerStartsIt() {
        var engine = engine(.key, 0)
        engine.config.grid[1].kind = .timer
        _ = hold(&engine, 0, for: 0.4)
        XCTAssertEqual(hold(&engine, 0, for: 2.1, x: 0.95, y: 0.5), [.actionChanged(nil), .actionPending(1), .timerBegan])
    }

    func testTypingPreventsBrowsingButClickingDoesNot() {
        var engine = browser(.rest)
        XCTAssertEqual(hold(&engine, 90, for: 0.6, x: 0.5, y: 0.5, busy: true), [.browseBegan, .actionPressed(level: 1)])
        _ = lift(&engine)
        for _ in 0..<100 {
            time += 0.01
            XCTAssertEqual(engine.process(
                touches: [Touch(id: 1, x: 0.5, y: 0.5, pressure: 90)], time: time,
                modifierHeld: { true }, isBusy: { true }, isTyping: { true }), [])
        }
    }

    /// Ohne Taste gilt ein ruhender Finger nach 1,5 Sekunden als abgelegt, gezählt ab der
    /// letzten Stufe.
    func testReachingLevelBuysTime() {
        var engine = engine(.rest, levels: [80])
        XCTAssertEqual(hold(&engine, 50, for: 1.5), [.actionBegan(0)])
        XCTAssertEqual(hold(&engine, 90, for: 1.2), [.actionPressed(level: 1)])
        XCTAssertEqual(lift(&engine), [.actionCommitted(0)])
    }

    // MARK: - Handfläche

    func testPalmStaysPalmUntilLifted() {
        var filter = PalmFilter()
        XCTAssertEqual(filter.fingers(in: [(1, 11, 3), (2, 9, 3)]), [1, 2])
        XCTAssertEqual(filter.fingers(in: [(1, 13.5, 3), (2, 9, 3)]), [2])
        XCTAssertEqual(filter.fingers(in: [(1, 10, 3), (2, 9, 3)]), [2], "Wieder schmaler, aber dieselbe Hand")
        XCTAssertEqual(filter.fingers(in: []), [])
        XCTAssertEqual(filter.fingers(in: [(1, 10, 3)]), [1])
    }

    func testPressedFingerIsNoPalm() {
        var filter = PalmFilter()
        XCTAssertEqual(filter.fingers(in: [(1, 10, 2)]), [1])
        XCTAssertEqual(filter.fingers(in: [(1, 14.1, 60)]), [1])
        XCTAssertEqual(filter.fingers(in: [(1, 19, 254)]), [1], "Bis zum zweiten Klick")
        filter = PalmFilter()
        XCTAssertEqual(filter.fingers(in: [(1, 19, 254)]), [], "So breit setzt kein Finger auf")
        // Mitten in einer Geste darf festes Drücken sie nicht abbrechen.
        filter = PalmFilter()
        XCTAssertEqual(filter.fingers(in: [(1, 19, 200)], active: 1), [1])
    }
}
