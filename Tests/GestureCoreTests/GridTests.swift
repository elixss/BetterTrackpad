import XCTest
@testable import GestureCore

final class GridTests: XCTestCase {
    private var time = 0.0
    private var held = true

    /// 4 × 3 Felder: Ecke unten links, innen ein Feld, rechts ein Regler, oben ein Timer.
    private let grid = [
        GridZone(x: 0...0.25, y: 0...0.333, kind: .action),
        GridZone(x: 0.25...0.5, y: 0.333...0.667, kind: .action),
        GridZone(x: 0.75...1, y: 0...1, kind: .slider(.volume, isHorizontal: false)),
        GridZone(x: 0.25...0.5, y: 0.667...1, kind: .timer),
    ]

    private func engine(_ activation: Activation) -> GestureEngine {
        time = 0
        held = true
        return GestureEngine(config: EngineConfig(grid: grid, activation: activation))
    }

    private func send(
        _ engine: inout GestureEngine, _ points: (Double, Double)..., after: Double = 0.01
    ) -> [GestureEvent] {
        time += after
        let touches = points.enumerated().map { Touch(id: $0.offset, x: $0.element.0, y: $0.element.1) }
        return engine.process(touches: touches, time: time, modifierHeld: { self.held })
    }

    func testKeyAndTapRunsZone() {
        var engine = engine(.key)
        _ = send(&engine, (0.1, 0.1))
        XCTAssertEqual(send(&engine, (0.1, 0.1), after: 0.05), [.actionBegan(0)])
        XCTAssertEqual(send(&engine), [.actionCommitted(0)])
    }

    func testEmptyCellsStayNormalTrackpad() {
        var engine = engine(.key)
        _ = send(&engine, (0.6, 0.1))
        XCTAssertEqual(send(&engine, (0.6, 0.1), after: 0.5), [])
        XCTAssertEqual(send(&engine), [])
        _ = send(&engine, (0.02, 0.6))
        XCTAssertEqual(send(&engine, (0.02, 0.8)), [])
    }

    func testNothingHappensWithoutKey() {
        var engine = engine(.key)
        held = false
        _ = send(&engine, (0.1, 0.1))
        XCTAssertEqual(send(&engine, (0.1, 0.1), after: 0.5), [])
        XCTAssertEqual(send(&engine), [])
    }

    func testSlidingChangesAndCancels() {
        var engine = engine(.key)
        _ = send(&engine, (0.1, 0.1))
        _ = send(&engine, (0.1, 0.1), after: 0.05)
        XCTAssertEqual(send(&engine, (0.35, 0.5)), [.actionChanged(1)])
        // Der Regler ist keine Aktion, dort wird abgebrochen.
        XCTAssertEqual(send(&engine, (0.9, 0.5)), [.actionChanged(nil)])
        XCTAssertEqual(send(&engine), [.actionCancelled])
    }

    func testSelectionDoesNotFlickerAtBorder() {
        var engine = engine(.key)
        _ = send(&engine, (0.2, 0.3))
        _ = send(&engine, (0.2, 0.3), after: 0.05)
        _ = send(&engine, (0.24, 0.32))
        XCTAssertEqual(send(&engine, (0.255, 0.34)), [])
        XCTAssertEqual(send(&engine, (0.3, 0.4)), [.actionChanged(1)])
    }

    func testSecondFingerCancels() {
        var engine = engine(.key)
        _ = send(&engine, (0.1, 0.1))
        _ = send(&engine, (0.1, 0.1), after: 0.05)
        XCTAssertEqual(send(&engine, (0.1, 0.1), (0.5, 0.5)), [.actionCancelled])
    }

    func testRestNeedsLongerInside() {
        var border = engine(.rest)
        _ = send(&border, (0.1, 0.1))
        XCTAssertEqual(send(&border, (0.1, 0.1), after: 0.31), [.actionBegan(0)])
        XCTAssertEqual(send(&border, after: 0.1), [.actionCommitted(0)])

        var inner = engine(.rest)
        _ = send(&inner, (0.35, 0.5))
        XCTAssertEqual(send(&inner, (0.35, 0.5), after: 0.31), [])
        XCTAssertEqual(send(&inner, (0.35, 0.5), after: 0.4), [.actionBegan(1)])
    }

    func testForgottenFingerRunsNothing() {
        var engine = engine(.rest)
        _ = send(&engine, (0.1, 0.1))
        _ = send(&engine, (0.1, 0.1), after: 0.31)
        XCTAssertEqual(send(&engine, (0.1, 0.1), after: 1.6), [.actionCancelled])
        XCTAssertEqual(send(&engine), [])
    }

    func testSliderAndTimerInGrid() {
        var engine = engine(.key)
        _ = send(&engine, (0.9, 0.3))
        XCTAssertEqual(send(&engine, (0.9, 0.33)), [.sliderBegan(.volume)])
        guard case .sliderChanged(.volume, let travel)? = send(&engine, (0.9, 0.73)).first else {
            return XCTFail("Kein Wert")
        }
        XCTAssertEqual(travel, 0.5, accuracy: 0.001)
        _ = send(&engine)
        _ = send(&engine, (0.3, 0.7))
        XCTAssertEqual(send(&engine, (0.3, 0.7), after: 0.31), [.armed])
        XCTAssertEqual(send(&engine, (0.3, 0.75)), [.timerBegan])
    }

    func testGridChangeDuringTouchIsSafe() {
        var engine = engine(.rest)
        _ = send(&engine, (0.35, 0.5))
        engine.config.grid = []
        XCTAssertEqual(send(&engine, (0.35, 0.5), after: 1), [])
        XCTAssertEqual(send(&engine), [])
    }

    // MARK: - Auswahl

    /// Sechs Einträge in zwei Zeilen zu je drei; das Feld liegt unten links.
    private func chooserEngine(_ activation: Activation) -> GestureEngine {
        var engine = engine(activation)
        engine.config.grid[0].kind = .chooser
        engine.config.choices = ChoiceGrid(count: 6)
        return engine
    }

    func testSlidingChoosesOnLift() {
        for activation in Activation.allCases {
            var engine = chooserEngine(activation)
            _ = send(&engine, (0.1, 0.1))
            XCTAssertEqual(send(&engine, (0.1, 0.1), after: 0.31), [.chooserBegan])
            XCTAssertEqual(send(&engine, (0.1, 0.11)), [])
            XCTAssertEqual(send(&engine, (0.5, 0.2)), [.chooserChanged(4)])
            // Die Taste ist hier egal, und über andere Felder darf man auch.
            held = false
            XCTAssertEqual(send(&engine, (0.9, 0.9), after: 1), [.chooserChanged(2)])
            XCTAssertEqual(send(&engine), [.chooserCommitted(2)])
        }
    }

    func testTapKeepsChooserOpen() {
        var engine = chooserEngine(.key)
        _ = send(&engine, (0.1, 0.1))
        XCTAssertEqual(send(&engine, (0.1, 0.1), after: 0.05), [.chooserBegan])
        XCTAssertEqual(send(&engine), [.chooserOpened])
        XCTAssertFalse(engine.isActive)
    }

    func testChooserCancels() {
        var engine = chooserEngine(.rest)
        engine.config.choices = ChoiceGrid(count: 5)
        _ = send(&engine, (0.1, 0.1))
        _ = send(&engine, (0.1, 0.1), after: 0.31)
        XCTAssertEqual(send(&engine, (0.4, 0.1)), [.chooserChanged(4)])
        XCTAssertEqual(send(&engine, (0.9, 0.1)), [.chooserChanged(nil)], "Dort liegt kein Eintrag")
        XCTAssertEqual(send(&engine), [.chooserCancelled])

        _ = send(&engine, (0.1, 0.1))
        _ = send(&engine, (0.1, 0.1), after: 0.31)
        XCTAssertEqual(send(&engine, (0.1, 0.1), (0.5, 0.5)), [.chooserCancelled])
        _ = send(&engine)

        _ = send(&engine, (0.1, 0.1))
        _ = send(&engine, (0.1, 0.1), after: 0.31)
        XCTAssertEqual(send(&engine, (0.1, 0.1), after: 3), [], "Ansehen darf dauern")
        XCTAssertEqual(send(&engine, (0.1, 0.1), after: 4), [.chooserCancelled])
    }

    func testChooserIsReachableFromOtherActions() {
        var engine = chooserEngine(.key)
        _ = send(&engine, (0.35, 0.5))
        XCTAssertEqual(send(&engine, (0.35, 0.5), after: 0.05), [.actionBegan(1)])
        XCTAssertEqual(send(&engine, (0.1, 0.1)), [.actionChanged(0)])
        XCTAssertEqual(send(&engine), [.actionCommitted(0)])
    }

    func testChoicesFillTrackpad() {
        for count in 1...20 {
            let choices = ChoiceGrid(count: count)
            for index in 0..<count {
                let touch = Touch(
                    id: 0, x: (Double(index % choices.columns) + 0.5) / Double(choices.columns),
                    y: 1 - (Double(index / choices.columns) + 0.5) / Double(choices.rows))
                XCTAssertEqual(choices.index(at: touch, current: nil, size: .fallback), index)
            }
        }
    }

    func testTutorialCoversGrid() {
        let lessons = TutorialLesson.all(for: grid)
        XCTAssertEqual(lessons, [
            TutorialLesson(zone: 0, goal: .action),
            TutorialLesson(zone: 2, goal: .slider(.volume, isHorizontal: false)),
            TutorialLesson(zone: 3, goal: .timer),
        ])
        var progress = TutorialProgress(lesson: lessons[0])
        progress.process(.actionBegan(1))
        XCTAssertEqual(progress.mistake, .otherZone)
        progress.process(.actionCommitted(1))
        XCTAssertEqual(progress.phase, .waiting)
        progress.process(.actionBegan(0))
        progress.process(.actionCommitted(0))
        XCTAssertEqual(progress.phase, .done)
    }
}
