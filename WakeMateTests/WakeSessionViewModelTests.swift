import XCTest
@testable import WakeMate

private struct SampleProvider: PuzzleProviding {
    func puzzles(in range: ClosedRange<Double>) async throws -> [Puzzle] { SamplePuzzles.all }
}
private final class MemStore: AlarmSessionStoring, @unchecked Sendable {
    var sessions: [UUID: AlarmSession] = [:]
    func load(_ id: UUID) -> AlarmSession? { sessions[id] }
    func save(_ s: AlarmSession) { sessions[s.alarmID] = s }
}
@MainActor private final class Recorder: AttemptRecording {
    var attempts: [PuzzleAttempt] = []; var saved: SkillEstimate?
    func record(_ a: PuzzleAttempt, ratingBefore: Double, ratingAfter: Double) { attempts.append(a) }
    func save(skill: SkillEstimate) { saved = skill }
}
private final class Scheduler: AlarmScheduling, @unchecked Sendable {
    var followUps: [Date] = []
    func requestAuthorization() async throws -> Bool { true }
    func schedule(_ r: AlarmRequest) async throws {}
    func scheduleFollowUp(for id: UUID, label: String, at date: Date) async throws { followUps.append(date) }
    func cancel(_ id: UUID) async throws {}
}

@MainActor
final class WakeSessionViewModelTests: XCTestCase {
    private func make(required: Int = 1) -> (WakeSessionViewModel, MemStore, Recorder, Scheduler) {
        let store = MemStore(), rec = Recorder(), sched = Scheduler()
        let vm = WakeSessionViewModel(
            session: AlarmSession(alarmID: UUID(), requiredPuzzles: required),
            skill: SkillEstimate(rating: 1000), mode: .balanced,
            provider: SampleProvider(), store: store, recorder: rec, scheduler: sched, advanceDelay: .milliseconds(1))
        return (vm, store, rec, sched)
    }

    func testSolvingRequiredPuzzleCompletesAlarmAndUpdatesSkill() async throws {
        let (vm, store, rec, _) = make()
        await vm.start()
        let puzzle = try XCTUnwrap(vm.currentPuzzle)
        for i in stride(from: 1, to: puzzle.moves.count, by: 2) { await vm.submitMove(puzzle.moves[i]) }
        XCTAssertEqual(vm.stage, .celebrating)
        XCTAssertEqual(rec.attempts.count, 1)
        XCTAssertTrue(store.sessions.values.first!.isCompleted)
    }

    func testWrongMoveDoesNotAdvance() async throws {
        let (vm, _, rec, _) = make()
        await vm.start()
        await vm.submitMove("a1a2")        // illegal or wrong for both samples
        XCTAssertEqual(vm.stage, .solving)
        XCTAssertTrue(rec.attempts.isEmpty)
    }

    func testSnoozeSchedulesFollowUpAndKeepsSession() async {
        let (vm, store, _, sched) = make(required: 2)
        await vm.start()
        let ok = await vm.snooze()
        XCTAssertTrue(ok)
        XCTAssertGreaterThanOrEqual(sched.followUps.count, 1)
        XCTAssertEqual(store.sessions.values.first?.snoozeCount, 1)
    }
}
