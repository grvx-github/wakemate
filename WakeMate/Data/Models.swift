import Foundation
import SwiftData

@Model public final class AttemptRecord {
    public var puzzleID: String
    public var date: Date
    public var solved: Bool
    public var wrongMoves: Int
    public var hintsUsed: Int
    public var seconds: Double
    public var puzzleRating: Double
    public var themes: [String]
    public var ratingBefore: Double
    public var ratingAfter: Double

    public init(puzzleID: String, date: Date = .now, solved: Bool, wrongMoves: Int, hintsUsed: Int,
                seconds: Double, puzzleRating: Double, themes: [String],
                ratingBefore: Double, ratingAfter: Double) {
        self.puzzleID = puzzleID; self.date = date; self.solved = solved
        self.wrongMoves = wrongMoves; self.hintsUsed = hintsUsed; self.seconds = seconds
        self.puzzleRating = puzzleRating; self.themes = themes
        self.ratingBefore = ratingBefore; self.ratingAfter = ratingAfter
    }
}

@Model public final class SkillProfile {
    public var skillData: Data
    public var updatedAt: Date
    public var chessComUsername: String?
    public var preferredCategoryRaw: String?
    /// Chess.com GAME rating (not a puzzle rating). Display only.
    public var gameRating: Int?
    public var lastRatingRefresh: Date?

    public init(skill: SkillEstimate, chessComUsername: String? = nil) {
        self.skillData = (try? JSONEncoder().encode(skill)) ?? Data()
        self.updatedAt = .now
        self.chessComUsername = chessComUsername
    }

    public var skill: SkillEstimate {
        get { (try? JSONDecoder().decode(SkillEstimate.self, from: skillData)) ?? SkillEstimate(rating: 800) }
        set { skillData = (try? JSONEncoder().encode(newValue)) ?? skillData; updatedAt = .now }
    }
}

@Model public final class AlarmModel {
    @Attribute(.unique) public var id: UUID
    public var label: String
    public var hour: Int
    public var minute: Int
    public var weekdayNumbers: [Int]          // 1 = Sunday ... 7 = Saturday; empty = one-time
    public var isEnabled: Bool
    public var snoozeSeconds: Double
    public var maxSnoozes: Int
    public var puzzleCount: Int
    public var morningDifficultyRaw: String

    public init(id: UUID = UUID(), label: String = "", hour: Int = 7, minute: Int = 0,
                weekdayNumbers: [Int] = [2, 3, 4, 5, 6], isEnabled: Bool = true,
                snoozeSeconds: Double = 300, maxSnoozes: Int = 3, puzzleCount: Int = 3,
                morningDifficulty: MorningDifficulty = .balanced) {
        self.id = id; self.label = label; self.hour = hour; self.minute = minute
        self.weekdayNumbers = weekdayNumbers; self.isEnabled = isEnabled
        self.snoozeSeconds = snoozeSeconds; self.maxSnoozes = maxSnoozes
        self.puzzleCount = puzzleCount; self.morningDifficultyRaw = morningDifficulty.rawValue
    }

    public var morningDifficulty: MorningDifficulty {
        get { MorningDifficulty(rawValue: morningDifficultyRaw) ?? .balanced }
        set { morningDifficultyRaw = newValue.rawValue }
    }

    public var request: AlarmRequest {
        let all: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        let days = weekdayNumbers.compactMap { (1...7).contains($0) ? all[$0 - 1] : nil }
        return AlarmRequest(id: id, label: label, hour: hour, minute: minute,
                            weekdays: days, snoozeSeconds: snoozeSeconds)
    }
}

@MainActor
public final class SwiftDataAttemptRecorder: AttemptRecording {
    private let context: ModelContext
    private let profile: SkillProfile
    private let kind: String
    public init(context: ModelContext, profile: SkillProfile, kind: String = "alarm") {
        self.context = context; self.profile = profile; self.kind = kind
    }

    public func record(_ a: PuzzleAttempt, ratingBefore: Double, ratingAfter: Double) {
        context.insert(AttemptRecord(puzzleID: a.puzzle.id, solved: a.solved, wrongMoves: a.wrongMoves,
                                     hintsUsed: a.hintsUsed, seconds: a.solveSeconds,
                                     puzzleRating: a.puzzle.rating, themes: a.puzzle.themes,
                                     ratingBefore: ratingBefore, ratingAfter: ratingAfter))
        try? context.save()
    }
    public func sessionCompleted(_ s: AlarmSession, seconds: Double) {
        context.insert(WakeCompletion(kind: kind, puzzles: s.requiredPuzzles, snoozes: s.snoozeCount, seconds: seconds))
        try? context.save()
    }
    public func save(skill: SkillEstimate) { profile.skill = skill; try? context.save() }
}

/// One finished wake-up (or daily challenge / assessment). Drives streaks and XP.
@Model public final class WakeCompletion {
    public var date: Date
    public var kind: String            // "alarm" | "daily" | "practice" | "assessment"
    public var puzzles: Int
    public var snoozes: Int
    public var seconds: Double
    public init(date: Date = .now, kind: String, puzzles: Int, snoozes: Int, seconds: Double) {
        self.date = date; self.kind = kind; self.puzzles = puzzles; self.snoozes = snoozes; self.seconds = seconds
    }
}

extension AttemptRecord {
    var snapshot: AttemptSnapshot {
        AttemptSnapshot(date: date, solved: solved, wrongMoves: wrongMoves, hintsUsed: hintsUsed,
                        seconds: seconds, themes: themes, ratingBefore: ratingBefore, ratingAfter: ratingAfter)
    }
}
