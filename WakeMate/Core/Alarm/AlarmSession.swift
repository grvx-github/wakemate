import Foundation

/// Pure, persistable state machine for "an alarm that must be earned off".
/// No UIKit/AlarmKit imports, so it is trivially testable.
public struct AlarmSession: Codable, Equatable, Sendable {
    public enum Phase: Codable, Equatable, Sendable {
        case ringing
        case solving
        case snoozed(until: Date)
        case completed
    }
    public enum Event: Sendable {
        case beganSolving
        case puzzleSolved
        case snooze(seconds: TimeInterval)
        case systemStoppedWithoutCompletion   // user hit Stop on the system alarm UI
        case snoozeElapsed
    }
    public enum Failure: Error, Equatable { case snoozeLimitReached, invalidTransition, alreadyCompleted }

    public let alarmID: UUID
    public let requiredPuzzles: Int
    public let maxSnoozes: Int
    public let startedAt: Date
    public private(set) var solved = 0
    public private(set) var snoozeCount = 0
    public private(set) var phase: Phase = .ringing

    public init(alarmID: UUID, requiredPuzzles: Int, maxSnoozes: Int = 3, startedAt: Date = .now) {
        self.alarmID = alarmID
        self.startedAt = startedAt
        self.requiredPuzzles = max(1, requiredPuzzles)
        self.maxSnoozes = maxSnoozes
    }

    public var remainingPuzzles: Int { max(0, requiredPuzzles - solved) }
    public var isCompleted: Bool { phase == .completed }
    /// A session older than 3 h belongs to a previous morning and must not be resumed.
    public func isFresh(at now: Date = .now) -> Bool { now.timeIntervalSince(startedAt) < 3 * 3600 }

    /// Returns a follow-up date when the app should (re)schedule an alert.
    @discardableResult
    public mutating func apply(_ event: Event, now: Date = .now) throws -> Date? {
        if phase == .completed { throw Failure.alreadyCompleted }
        switch event {
        case .beganSolving:
            phase = .solving
            return nil
        case .puzzleSolved:
            guard phase == .solving else { throw Failure.invalidTransition }
            solved += 1
            if solved >= requiredPuzzles { phase = .completed }
            return nil
        case .snooze(let seconds):
            guard snoozeCount < maxSnoozes else { throw Failure.snoozeLimitReached }
            snoozeCount += 1
            let until = now.addingTimeInterval(seconds)
            phase = .snoozed(until: until)
            return until                                    // puzzles solved so far are kept
        case .systemStoppedWithoutCompletion:
            // iOS lets the user stop the system alarm. We can't prevent that, so we re-arm.
            let until = now.addingTimeInterval(180)
            phase = .snoozed(until: until)
            return until
        case .snoozeElapsed:
            phase = .ringing
            return nil
        }
    }
}

/// Persists the session so it survives termination. Use an App Group suite so
/// App Intents running outside the app process can read it.
public protocol AlarmSessionStoring: Sendable {
    func load(_ id: UUID) -> AlarmSession?
    func save(_ session: AlarmSession)
}

public final class UserDefaultsSessionStore: AlarmSessionStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    public init(suite: String = "group.com.wakemate.app") {
        defaults = UserDefaults(suiteName: suite) ?? .standard
    }
    public func load(_ id: UUID) -> AlarmSession? {
        defaults.data(forKey: id.uuidString).flatMap { try? JSONDecoder().decode(AlarmSession.self, from: $0) }
    }
    public func save(_ s: AlarmSession) {
        defaults.set(try? JSONEncoder().encode(s), forKey: s.alarmID.uuidString)
    }
}
