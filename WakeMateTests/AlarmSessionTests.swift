import XCTest
@testable import WakeMate

final class AlarmSessionTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)
    func make(_ n: Int = 3) -> AlarmSession { .init(alarmID: UUID(), requiredPuzzles: n, maxSnoozes: 2) }

    func testCompletesAfterRequiredPuzzles() throws {
        var s = make(2)
        try s.apply(.beganSolving, now: now)
        try s.apply(.puzzleSolved, now: now)
        XCTAssertFalse(s.isCompleted)
        try s.apply(.puzzleSolved, now: now)
        XCTAssertTrue(s.isCompleted)
    }
    func testSnoozeKeepsProgress() throws {
        var s = make(3)
        try s.apply(.beganSolving, now: now)
        try s.apply(.puzzleSolved, now: now)
        let until = try s.apply(.snooze(seconds: 300), now: now)
        XCTAssertEqual(until, now.addingTimeInterval(300))
        XCTAssertEqual(s.remainingPuzzles, 2)
    }
    func testSnoozeLimit() throws {
        var s = make()
        try s.apply(.snooze(seconds: 60), now: now)
        try s.apply(.snooze(seconds: 60), now: now)
        XCTAssertThrowsError(try s.apply(.snooze(seconds: 60), now: now)) {
            XCTAssertEqual($0 as? AlarmSession.Failure, .snoozeLimitReached)
        }
    }
    func testSystemStopRearms() throws {
        var s = make()
        let until = try s.apply(.systemStoppedWithoutCompletion, now: now)
        XCTAssertEqual(until, now.addingTimeInterval(180))
    }
    func testCannotSolveBeforeSolving() {
        var s = make()
        XCTAssertThrowsError(try s.apply(.puzzleSolved, now: now))
    }
    func testCodableRoundTripSurvivesRelaunch() throws {
        var s = make()
        try s.apply(.snooze(seconds: 120), now: now)
        let back = try JSONDecoder().decode(AlarmSession.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(s, back)
    }
}
