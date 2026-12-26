import XCTest
@testable import GestureCore

final class DetentTrackerTests: XCTestCase {
    func testFullSweepStopsAtEveryFivePercent() {
        var tracker = DetentTracker(value: 0)
        let values = (1...1000).compactMap { tracker.update(Double($0) / 1000) }
        XCTAssertEqual(values, (1...20).map { Double($0) / 20 })
    }

    func testJitterBetweenStepsStaysPut() {
        var tracker = DetentTracker(value: 0.50)
        for value in [0.524, 0.526, 0.523, 0.527] { XCTAssertNil(tracker.update(value)) }
        XCTAssertEqual(tracker.update(0.55), 0.55)
        XCTAssertNil(tracker.update(0.526))
        XCTAssertEqual(tracker.update(0.50), 0.50)
    }

    func testFastSwipeStillSnaps() {
        var tracker = DetentTracker(value: 0.2)
        XCTAssertEqual(tracker.update(0.374), 0.35)
    }

    func testCrookedStartSnapsInSwipeDirection() {
        var up = DetentTracker(value: 0.36)
        XCTAssertNil(up.update(0.361))
        XCTAssertEqual(up.update(0.39), 0.40)
        var down = DetentTracker(value: 0.36)
        XCTAssertEqual(down.update(0.355), 0.35)
    }
}
