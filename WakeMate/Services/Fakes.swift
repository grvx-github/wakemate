import Foundation

/// Used for practice, daily challenge and the onboarding assessment: sessions that
/// are not tied to a real alarm.
public final class InMemorySessionStore: AlarmSessionStoring, @unchecked Sendable {
    private var items: [UUID: AlarmSession] = [:]
    public init() {}
    public func load(_ id: UUID) -> AlarmSession? { items[id] }
    public func save(_ s: AlarmSession) { items[s.alarmID] = s }
}

public struct NoopAlarmScheduler: AlarmScheduling {
    public init() {}
    public func requestAuthorization() async throws -> Bool { true }
    public func schedule(_ request: AlarmRequest) async throws {}
    public func scheduleFollowUp(for id: UUID, label: String, at date: Date) async throws {}
    public func cancel(_ id: UUID) async throws {}
}

@MainActor
public final class NoopAttemptRecorder: AttemptRecording {
    public init() {}
    public func record(_ attempt: PuzzleAttempt, ratingBefore: Double, ratingAfter: Double) {}
    public func save(skill: SkillEstimate) {}
}
