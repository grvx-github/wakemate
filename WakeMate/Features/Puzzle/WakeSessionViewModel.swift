import Foundation
import Observation

@MainActor
public protocol AttemptRecording {
    func record(_ attempt: PuzzleAttempt, ratingBefore: Double, ratingAfter: Double)
    func save(skill: SkillEstimate)
    func sessionCompleted(_ session: AlarmSession, seconds: Double)
}
public extension AttemptRecording {
    func sessionCompleted(_ session: AlarmSession, seconds: Double) {}
}

/// Drives one wake-up: pick puzzle -> validate moves -> update skill -> advance the AlarmSession.
@MainActor @Observable
public final class WakeSessionViewModel {
    public enum Stage: Equatable { case loading, solving, celebrating, failed(String) }

    public private(set) var stage: Stage = .loading
    public private(set) var session: AlarmSession
    public private(set) var skill: SkillEstimate
    public private(set) var fen = ""
    public private(set) var sideToMoveIsWhite = true
    public private(set) var message: String?
    public private(set) var hintSquare: String?
    public private(set) var currentPuzzle: Puzzle?
    public private(set) var wrongMovesThisPuzzle = 0

    /// Stuck users can skip after two wrong moves. The skip counts as a miss for skill
    /// purposes but not toward the alarm, so it can't be used to dodge the requirement.
    public var canSkip: Bool { stage == .solving && wrongMovesThisPuzzle >= 2 }

    private let mode: MorningDifficulty
    private let engine: AdaptiveEngine
    private let provider: PuzzleProviding
    private let store: AlarmSessionStoring
    private let recorder: AttemptRecording
    private let scheduler: AlarmScheduling
    private let label: String
    private let snoozeSeconds: TimeInterval
    private let advanceDelay: Duration
    private let safetyNet: Bool

    private var puzzleSession: PuzzleSession<ChessKitPosition>?
    private var startedAt = Date()
    private var sessionStartedAt = Date()
    private var hasStarted = false
    private var seen = Set<String>()
    private var lastRating: Double?

    private static let cheers = ["Nice one.", "Sharp.", "Clean.", "That's the move.", "Good eye.", "Well found."]

    /// `safetyNet`: for real alarms only. While puzzles are being solved we keep a follow-up
    /// alarm armed, so falling back asleep mid-session re-rings instead of silently ending.
    public init(session: AlarmSession, skill: SkillEstimate, mode: MorningDifficulty,
                label: String = "", snoozeSeconds: TimeInterval = 300,
                provider: PuzzleProviding, store: AlarmSessionStoring,
                recorder: AttemptRecording, scheduler: AlarmScheduling,
                engine: AdaptiveEngine = AdaptiveEngine(), advanceDelay: Duration = .milliseconds(900),
                safetyNet: Bool = true) {
        self.session = session; self.skill = skill; self.mode = mode; self.label = label
        self.snoozeSeconds = snoozeSeconds; self.provider = provider; self.store = store
        self.recorder = recorder; self.scheduler = scheduler; self.engine = engine
        self.advanceDelay = advanceDelay; self.safetyNet = safetyNet
    }

    public func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        if let saved = store.load(session.alarmID), !saved.isCompleted { session = saved }   // resume after relaunch
        sessionStartedAt = Date()
        try? session.apply(.beganSolving)
        store.save(session)
        if safetyNet {
            try? await scheduler.stopRinging(for: session.alarmID)   // quiet while the user is actively solving
            await armSafetyNet()
        }
        await loadNext()
    }

    public func submitMove(_ uci: String) async {
        guard stage == .solving, var ps = puzzleSession else { return }
        let verdict = ps.submit(uci)
        puzzleSession = ps
        hintSquare = nil
        switch verdict {
        case .illegal:                    // not a mistake, just a bad drag
            message = nil
        case .incorrect:
            wrongMovesThisPuzzle = ps.wrongMoves
            message = "Not quite. Look again."
        case .correct:
            fen = ps.position.fen
            message = nil
        case .solved:
            fen = ps.position.fen
            await finish(solved: true)
        }
    }

    public func hint() {
        guard stage == .solving, var ps = puzzleSession else { return }
        hintSquare = ps.hint()
        puzzleSession = ps
    }

    public func skip() async {
        guard canSkip else { return }
        await finish(solved: false)
    }

    public func retry() async { await loadNext() }

    /// Returns true if the snooze was accepted (caller should close the puzzle UI).
    public func snooze() async -> Bool {
        do {
            let until = try session.apply(.snooze(seconds: snoozeSeconds))
            store.save(session)
            try? await scheduler.cancelFollowUps(for: session.alarmID)
            if let until { try await scheduler.scheduleFollowUp(for: session.alarmID, label: label, at: until) }
            return true
        } catch {
            message = "No snoozes left. You've got this."
            return false
        }
    }

    // MARK: - Private

    private func armSafetyNet() async {
        guard safetyNet else { return }
        try? await scheduler.cancelFollowUps(for: session.alarmID)
        try? await scheduler.scheduleFollowUp(for: session.alarmID, label: label,
                                              at: Date().addingTimeInterval(300))
    }

    private func loadNext() async {
        if session.isCompleted { stage = .celebrating; return }
        stage = .loading
        let target = engine.targetRating(skill: skill, index: session.solved, total: session.requiredPuzzles,
                                         mode: mode, previousPuzzleRating: lastRating)
        do {
            let pool = try await provider.puzzles(in: (target - 300)...(target + 300))
            let descriptors = pool.map(\.descriptor)
            var rng = SystemRandomNumberGenerator()
            let pick = engine.nextPuzzle(from: descriptors, skill: skill, target: target, recentIDs: seen, using: &rng)
                ?? engine.nextPuzzle(from: descriptors, skill: skill, target: target, recentIDs: [], using: &rng)
            guard let pick, let puzzle = pool.first(where: { $0.id == pick.id }),
                  let start = ChessKitPosition(fen: puzzle.fen) else {
                stage = .failed("No puzzles available. Check your puzzle pack and try again.")
                return
            }
            let ps = PuzzleSession(start: start, moves: puzzle.moves)
            puzzleSession = ps
            currentPuzzle = puzzle
            seen.insert(puzzle.id)
            lastRating = puzzle.rating
            fen = ps.position.fen
            sideToMoveIsWhite = fen.split(separator: " ").dropFirst().first == "w"
            wrongMovesThisPuzzle = 0
            hintSquare = nil
            startedAt = Date()
            stage = .solving
        } catch {
            stage = .failed("Couldn't load puzzles.")
        }
    }

    private func finish(solved: Bool) async {
        guard let puzzle = currentPuzzle, let ps = puzzleSession else { return }
        let attempt = PuzzleAttempt(puzzle: puzzle.descriptor, solved: solved, wrongMoves: ps.wrongMoves,
                                    hintsUsed: ps.hintsUsed, solveSeconds: Date().timeIntervalSince(startedAt))
        let before = skill.rating
        skill = engine.updated(skill, after: attempt)
        recorder.record(attempt, ratingBefore: before, ratingAfter: skill.rating)
        recorder.save(skill: skill)

        if solved {
            try? session.apply(.puzzleSolved)
            store.save(session)
            message = Self.cheers[session.solved % Self.cheers.count]
            if session.isCompleted {
                recorder.sessionCompleted(session, seconds: Date().timeIntervalSince(sessionStartedAt))
                if safetyNet { try? await scheduler.cancelFollowUps(for: session.alarmID) }
                stage = .celebrating
                return
            }
            await armSafetyNet()
            try? await Task.sleep(for: advanceDelay)
        }
        await loadNext()
    }
}
