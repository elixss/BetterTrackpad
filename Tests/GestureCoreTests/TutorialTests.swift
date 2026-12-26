import XCTest
@testable import GestureCore

final class TutorialTests: XCTestCase {
    private let grid = GestureEngineTests.grid
    private let volume = TutorialLesson(zone: 1, goal: .slider(.volume, isHorizontal: false))
    private let action = TutorialLesson(zone: 3, goal: .action)
    private let timer = TutorialLesson(zone: 5, goal: .timer)

    private func progress(_ lesson: TutorialLesson, _ events: [GestureEvent]) -> TutorialProgress {
        var progress = TutorialProgress(lesson: lesson)
        events.forEach { progress.process($0) }
        return progress
    }

    /// Jede Art nur einmal, auch wenn es wie hier zwei Aktionen gibt.
    func testLessonsFollowGrid() {
        XCTAssertEqual(TutorialLesson.all(for: grid), [
            action, volume,
            TutorialLesson(zone: 0, goal: .slider(.brightness, isHorizontal: false)),
            TutorialLesson(zone: 2, goal: .slider(.media, isHorizontal: true)),
            timer,
        ])
        XCTAssertEqual(TutorialLesson.all(for: []), [])
    }

    func testSliderNeedsRealMovement() {
        let short = progress(volume, [
            .sliderBegan(.volume), .sliderChanged(.volume, travel: 0.04),
            .sliderEnded(.volume, travel: 0.04),
        ])
        XCTAssertEqual(short.phase, .waiting)
        XCTAssertEqual(short.mistake, .incomplete)

        // Hin und zurück zählt: Entscheidend ist der weiteste Punkt.
        let full = progress(volume, [
            .sliderBegan(.volume), .sliderChanged(.volume, travel: -0.3),
            .sliderChanged(.volume, travel: 0), .sliderEnded(.volume, travel: 0),
        ])
        XCTAssertEqual(full.phase, .done)
        XCTAssertNil(full.mistake)
    }

    func testOtherZoneIsReported() {
        let result = progress(volume, [
            .armed, .sliderBegan(.brightness), .sliderChanged(.brightness, travel: 0.5),
            .sliderEnded(.brightness, travel: 0.5),
        ])
        XCTAssertEqual(result.phase, .waiting)
        XCTAssertEqual(result.mistake, .otherZone)
    }

    func testActionNeedsChoice() {
        XCTAssertEqual(progress(action, [.actionBegan(3), .actionChanged(nil)]).phase, .started)
        XCTAssertEqual(
            progress(action, [.actionBegan(3), .actionChanged(nil), .actionCancelled]).mistake,
            .incomplete)
        XCTAssertEqual(progress(action, [.actionBegan(3), .actionCommitted(3)]).phase, .done)
    }

    func testTimer() {
        XCTAssertEqual(
            progress(timer, [
                .armed, .timerBegan, .timerChanged(hours: 0, minutes: 5),
                .timerChanged(hours: 0, minutes: 0),
            ]).phase, .started)
        XCTAssertEqual(
            progress(timer, [
                .armed, .timerBegan, .timerChanged(hours: 1, minutes: 0),
                .timerCommitted(hours: 1, minutes: 0),
            ]).phase, .done)
    }

    func testLiftingAfterArmedStartsOver() {
        var result = progress(timer, [.armed])
        XCTAssertEqual(result.phase, .started)
        result.touchesEnded()
        XCTAssertEqual(result.phase, .waiting)
        XCTAssertEqual(result.mistake, .incomplete)
    }

    func testFinishedLessonStaysFinished() {
        var result = progress(timer, [.timerBegan, .timerCommitted(hours: 1, minutes: 0)])
        result.touchesEnded()
        result.process(.sliderBegan(.volume))
        XCTAssertEqual(result.phase, .done)
        XCTAssertNil(result.mistake)
    }

    /// Spielt echte Fingerdaten durch die Erkennung, in beiden Modi.
    func testEngineCompletesSliderInBothModes() {
        for activation in Activation.allCases {
            let config = EngineConfig(grid: grid, activation: activation)
            var engine = GestureEngine(config: config)
            var progress = TutorialProgress(lesson: volume)
            func frame(_ touches: [Touch], _ time: Double) {
                engine.process(touches: touches, time: time, modifierHeld: { activation == .key })
                    .forEach { progress.process($0) }
            }
            for step in 0...50 { frame([Touch(id: 1, x: 0.97, y: 0.3)], Double(step) * 0.01) }
            for step in 1...40 {
                frame([Touch(id: 1, x: 0.97, y: 0.3 + Double(step) * 0.01)], 0.5 + Double(step) * 0.01)
            }
            XCTAssertEqual(progress.phase, .moved, "\(activation)")
            frame([], 1)
            XCTAssertEqual(progress.phase, .done, "\(activation)")
        }
    }

    /// Zeit bis `armed` in Sekunden, gemessen in Schritten von 10 ms.
    private func armingTime(_ activation: Activation, rest: Double, x: Double, y: Double) -> Double? {
        let config = EngineConfig(grid: grid, activation: activation, restDuration: rest)
        var engine = GestureEngine(config: config)
        for step in 0...300 {
            let time = Double(step) * 0.01
            let events = engine.process(
                touches: [Touch(id: 1, x: x, y: y)], time: time, modifierHeld: { true })
            if events.contains(.armed) { return time }
        }
        return nil
    }

    func testRestDurationIsAdjustable() throws {
        for rest in [0.2, 0.3, 1.5] {
            let border = try XCTUnwrap(armingTime(.rest, rest: rest, x: 0.97, y: 0.5))
            XCTAssertEqual(border, rest, accuracy: 0.011)
            // Im Inneren dauert es immer etwas länger.
            let inner = try XCTUnwrap(armingTime(.rest, rest: rest, x: 0.5, y: 0.5))
            XCTAssertEqual(inner, rest + 0.4, accuracy: 0.011)
        }
    }

    func testRestDurationDoesNotAffectKeyMode() throws {
        let inner = try XCTUnwrap(armingTime(.key, rest: 1.5, x: 0.5, y: 0.5))
        XCTAssertEqual(inner, 0.3, accuracy: 0.011)
    }
}
