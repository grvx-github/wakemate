import XCTest
@testable import WakeMate

final class GamificationTests: XCTestCase {
    let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    func d(_ m: Int, _ day: Int, _ h: Int = 12) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h))! }

    func testStreakCountsConsecutiveDays() {
        let days = [d(11, 25), d(11, 26), d(11, 27)]
        XCTAssertEqual(Gamification.streak(completionDays: days, today: d(11, 27), calendar: cal).current, 3)
    }
    func testStreakSurvivesUntilTodaysAlarmHasRung() {
        let days = [d(11, 25), d(11, 26), d(11, 27)]
        XCTAssertEqual(Gamification.streak(completionDays: days, today: d(11, 28, 6), calendar: cal).current, 3)
        XCTAssertEqual(Gamification.streak(completionDays: days, today: d(11, 29), calendar: cal).current, 0)
    }
    func testBestStreakSurvivesGap() {
        let days = [d(11, 1), d(11, 2), d(11, 3), d(11, 4), d(11, 10)]
        let s = Gamification.streak(completionDays: days, today: d(11, 10), calendar: cal)
        XCTAssertEqual(s.best, 4); XCTAssertEqual(s.current, 1)
    }
    func testLevels() {
        XCTAssertEqual(Gamification.level(forXP: 0).level, 1)
        XCTAssertEqual(Gamification.level(forXP: 50).level, 2)
        XCTAssertEqual(Gamification.level(forXP: 50).progress, 0, accuracy: 0.001)
    }
    func testXPRewardsCleanSolves() {
        let clean = AttemptSnapshot(date: d(11, 1), solved: true, wrongMoves: 0, hintsUsed: 0, seconds: 10, themes: [], ratingBefore: 1000, ratingAfter: 1010)
        let messy = AttemptSnapshot(date: d(11, 1), solved: true, wrongMoves: 1, hintsUsed: 0, seconds: 10, themes: [], ratingBefore: 1000, ratingAfter: 1005)
        XCTAssertEqual(Gamification.totalXP(attempts: [clean], alarmCompletions: 0, bonusCompletions: 0), 15)
        XCTAssertEqual(Gamification.totalXP(attempts: [messy], alarmCompletions: 0, bonusCompletions: 0), 10)
    }
    func testBadges() {
        var s = LifetimeStats(); s.bestStreak = 7; s.completions = 7
        XCTAssertTrue(Badge.streak7.isEarned(s)); XCTAssertTrue(Badge.firstWake.isEarned(s)); XCTAssertFalse(Badge.streak30.isEarned(s))
    }
    func testWeeklySummary() {
        func a(_ solved: Bool, _ theme: String, _ day: Int) -> AttemptSnapshot {
            .init(date: d(11, day), solved: solved, wrongMoves: 0, hintsUsed: 0, seconds: 20, themes: [theme], ratingBefore: 1000, ratingAfter: 1000)
        }
        let list = [a(true, "fork", 24), a(true, "fork", 25), a(true, "fork", 26), a(false, "pin", 24), a(false, "pin", 25), a(true, "pin", 26)]
        let w = Gamification.weekly(attempts: list, now: d(11, 27))
        XCTAssertEqual(w.solved, 4); XCTAssertEqual(w.attempted, 6)
        XCTAssertEqual(w.strongestTheme, "fork"); XCTAssertEqual(w.weakestTheme, "pin")
    }
    func testConsistencyFullWindow() {
        let days = (0..<14).map { d(11, 27 - $0) }
        XCTAssertEqual(Gamification.consistency(completionDays: days, expectedWeekdays: [], today: d(11, 27), calendar: cal), 1.0)
    }

    // 27 Nov 2026 is a Friday (weekday 6).
    func spec(enabled: Bool = true) -> AlarmSpec { .init(id: UUID(), hour: 7, minute: 0, weekdayNumbers: [2, 3, 4, 5, 6], isEnabled: enabled) }
    func testNextAlarmLaterToday() {
        XCTAssertEqual(NextAlarm.date(for: spec(), after: d(11, 27, 6), calendar: cal), d(11, 27, 7))
    }
    func testNextAlarmSkipsWeekend() {
        XCTAssertEqual(NextAlarm.date(for: spec(), after: d(11, 27, 8), calendar: cal), d(11, 30, 7))
    }
    func testDisabledAlarmHasNoNextDate() {
        XCTAssertNil(NextAlarm.date(for: spec(enabled: false), after: d(11, 27, 6), calendar: cal))
    }
}
