import CMultitouch
import XCTest
@testable import GestureCore

final class GestureEngineTests: XCTestCase {
    /// Aufgeteilt wie die Vorlage „Ränder“.
    static let grid = [
        GridZone(x: 0...0.1, y: 0...1, kind: .slider(.brightness, isHorizontal: false)),
        GridZone(x: 0.9...1, y: 0...1, kind: .slider(.volume, isHorizontal: false)),
        GridZone(x: 0.1...0.9, y: 0...0.15, kind: .slider(.media, isHorizontal: true)),
        GridZone(x: 0.1...0.5, y: 0.85...1, kind: .action),
        GridZone(x: 0.5...0.9, y: 0.85...1, kind: .action),
        GridZone(x: 0.4...0.6, y: 0.35...0.65, kind: .timer),
    ]

    private var engine: GestureEngine!
    private var held = true
    private var time = 0.0
    private var busy = false

    override func setUp() {
        engine = GestureEngine(config: EngineConfig(grid: Self.grid))
        held = true
        time = 0
        busy = false
    }

    @discardableResult
    private func send(_ points: (Double, Double)..., after: Double = 0.01) -> [GestureEvent] {
        time += after
        let touches = points.enumerated().map { Touch(id: $0.offset, x: $0.element.0, y: $0.element.1) }
        return engine.process(touches: touches, time: time, modifierHeld: { self.held }, isBusy: { self.busy })
    }

    func testContactLayoutMatchesFramework() {
        XCTAssertEqual(MemoryLayout<BTContact>.stride, 96)
        XCTAssertEqual(MemoryLayout<BTContact>.offset(of: \.normalized), 32)
        XCTAssertEqual(MemoryLayout<BTContact>.offset(of: \.pressure), 52)
        XCTAssertEqual(MemoryLayout<BTContact>.offset(of: \.majorAxis), 60)
    }

    func testRightEdgeControlsVolumeUpwards() {
        send((0.97, 0.3))
        XCTAssertEqual(send((0.97, 0.33)), [.sliderBegan(.volume)])
        guard case .sliderChanged(.volume, let travel)? = send((0.97, 0.73)).first else {
            return XCTFail("Kein Wert")
        }
        XCTAssertEqual(travel, 0.5, accuracy: 0.001)
        guard case .sliderEnded(.volume, _)? = send().first else { return XCTFail("Kein Ende") }
        XCTAssertFalse(engine.isActive)
    }

    func testLeftEdgeControlsBrightnessDownwards() {
        send((0.03, 0.7))
        XCTAssertEqual(send((0.03, 0.66)), [.sliderBegan(.brightness)])
        guard case .sliderChanged(.brightness, let travel)? = send((0.03, 0.5)).first else {
            return XCTFail("Kein Wert")
        }
        XCTAssertLessThan(travel, 0)
    }

    func testBottomEdgeControlsMedia() {
        send((0.5, 0.05))
        XCTAssertEqual(send((0.53, 0.05)), [.sliderBegan(.media)])
    }

    func testNothingHappensWithoutModifier() {
        held = false
        send((0.97, 0.3))
        XCTAssertEqual(send((0.97, 0.6), after: 0.2), [])
        held = true
        XCTAssertEqual(send((0.97, 0.8)), [], "Taste kam zu spät")
    }

    func testModifierMayArriveSlightlyLate() {
        held = false
        send((0.97, 0.3))
        held = true
        XCTAssertEqual(send((0.97, 0.4), after: 0.1), [.sliderBegan(.volume)])
    }

    func testTouchStartingOutsideIsIgnored() {
        send((0.3, 0.5))
        XCTAssertEqual(send((0.97, 0.5)), [])
        XCTAssertEqual(send((0.97, 0.8)), [])
    }

    func testSecondFingerBeforeStartRejects() {
        send((0.97, 0.3))
        XCTAssertEqual(send((0.97, 0.3), (0.5, 0.5)), [])
        XCTAssertEqual(send((0.97, 0.6)), [])
    }

    func testMovingSidewaysIsNotASlider() {
        send((0.97, 0.5))
        XCTAssertEqual(send((0.9, 0.5)), [])
        XCTAssertEqual(send((0.9, 0.9)), [])
    }

    func testReleasingModifierCancelsAction() {
        send((0.3, 0.95))
        send((0.3, 0.95), after: 0.05)
        held = false
        XCTAssertEqual(send((0.3, 0.95)), [])
        XCTAssertEqual(send((0.3, 0.95), after: 0.3), [.actionCancelled])
        XCTAssertEqual(send(), [])
    }

    func testReleasingModifierAndFingerTogetherStillRuns() {
        send((0.3, 0.95))
        send((0.3, 0.95), after: 0.05)
        held = false
        XCTAssertEqual(send((0.3, 0.95)), [])
        XCTAssertEqual(send(after: 0.05), [.actionCommitted(3)])
    }

    func testLateReleaseRunsNothing() {
        send((0.3, 0.95))
        send((0.3, 0.95), after: 0.05)
        held = false
        send((0.3, 0.95))
        XCTAssertEqual(send(after: 0.3), [.actionCancelled])
    }

    func testResetEndsRunningGesture() {
        send((0.3, 0.95))
        send((0.3, 0.95), after: 0.05)
        XCTAssertEqual(engine.reset(), [.actionCancelled])
        XCTAssertFalse(engine.isActive)
    }

    // MARK: - Finger liegen lassen

    private func useRest() {
        engine.config.activation = .rest
        held = false
    }

    func testRestingStartsEverySlider() {
        useRest()
        let cases: [((Double, Double), (Double, Double), SliderFunction)] = [
            ((0.97, 0.3), (0.97, 0.4), .volume),
            ((0.03, 0.3), (0.03, 0.4), .brightness),
            ((0.5, 0.05), (0.6, 0.05), .media),
        ]
        for (start, end, function) in cases {
            XCTAssertEqual(send(start), [])
            XCTAssertEqual(send(start, after: 0.2), [])
            XCTAssertEqual(send(start, after: 0.11), [.armed])
            XCTAssertEqual(send(end), [.sliderBegan(function)])
            XCTAssertEqual(send(), [.sliderEnded(function, travel: 0)])
        }
    }

    func testMovingBeforeRestedIsIgnored() {
        useRest()
        send((0.97, 0.3))
        XCTAssertEqual(send((0.97, 0.4), after: 0.1), [])
        XCTAssertEqual(send((0.97, 0.4), after: 0.5), [])
    }

    func testRestingWhileBusyIsIgnored() {
        useRest()
        busy = true
        send((0.5, 0.05))
        XCTAssertEqual(send((0.5, 0.05), after: 0.35), [])
        busy = false
        XCTAssertEqual(send((0.6, 0.05), after: 0.35), [])
    }

    func testSecondFingerEndsRestGesture() {
        useRest()
        send((0.97, 0.3))
        send((0.97, 0.3), after: 0.35)
        send((0.97, 0.4))
        XCTAssertEqual(send((0.97, 0.4), (0.5, 0.5)), [.sliderEnded(.volume, travel: 0)])
    }

    func testRestingSlidesBetweenActions() {
        useRest()
        send((0.3, 0.95))
        XCTAssertEqual(send((0.3, 0.95), after: 0.35), [.actionBegan(3)])
        XCTAssertEqual(send((0.7, 0.95)), [.actionChanged(4)])
        XCTAssertEqual(send(), [.actionCommitted(4)])
    }

    // MARK: - Timer

    /// Legt den Finger auf den Timer und beginnt die Bewegung.
    private func startTimer() {
        send((0.5, 0.5))
        XCTAssertEqual(send((0.5, 0.5), after: 0.75), [.armed])
        XCTAssertEqual(send((0.52, 0.5)), [.timerBegan])
    }

    func testDiagonalSetsHoursAndMinutesTogether() {
        useRest()
        startTimer()
        // 13 mm hoch und 10 mm nach rechts.
        XCTAssertEqual(send((0.6, 0.6625)), [.timerChanged(hours: 2, minutes: 10)])
        XCTAssertEqual(send(), [.timerCommitted(hours: 2, minutes: 10)])
    }

    func testTimerBackToZeroCancels() {
        useRest()
        startTimer()
        XCTAssertEqual(send((0.6, 0.5)), [.timerChanged(hours: 0, minutes: 10)])
        XCTAssertEqual(send((0.5, 0.5)), [.timerChanged(hours: 0, minutes: 0)])
        XCTAssertEqual(send(), [.timerCancelled])
    }

    func testSecondFingerCancelsTimer() {
        useRest()
        startTimer()
        send((0.6, 0.5))
        XCTAssertEqual(send((0.6, 0.5), (0.2, 0.5)), [.timerCancelled])
    }

    func testFingerLeftOnTimerMovesPointerAgain() {
        useRest()
        send((0.5, 0.5))
        XCTAssertEqual(send((0.5, 0.5), after: 0.75), [.armed])
        XCTAssertEqual(send((0.7, 0.5), after: 2), [])
        XCTAssertFalse(engine.isActive)
    }

    func testTimerNeedsKeyInKeyMode() {
        held = false
        send((0.5, 0.5))
        XCTAssertEqual(send((0.5, 0.5), after: 0.75), [])
        send()
        held = true
        send((0.5, 0.5))
        XCTAssertEqual(send((0.5, 0.5), after: 0.35), [.armed])
    }

    func testTimerStepsDoNotFlicker() {
        var dial = TimerDial()
        XCTAssertTrue(dial.move(right: 4.6, up: 0))
        XCTAssertFalse(dial.move(right: -0.5, up: 0))
        XCTAssertEqual(dial.minutes, 5)
        XCTAssertTrue(dial.move(right: 500, up: 500))
        XCTAssertEqual(dial.hours, TimerDial.maxHours)
        XCTAssertEqual(dial.minutes, 55)
    }
}
