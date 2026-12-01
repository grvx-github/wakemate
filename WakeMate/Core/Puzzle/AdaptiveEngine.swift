import Foundation

// MARK: - Models

public enum MorningDifficulty: String, Codable, CaseIterable, Sendable {
    case gentle, balanced, sharp
    /// Target offset (rating points) relative to the user's rating after the warm-up.
    var baseOffset: Double {
        switch self { case .gentle: return -150; case .balanced: return -50; case .sharp: return 50 }
    }
    /// Extra offset reached by the final puzzle of the session.
    var rampOffset: Double {
        switch self { case .gentle: return 60; case .balanced: return 100; case .sharp: return 150 }
    }
}

public struct SkillEstimate: Codable, Equatable, Sendable {
    public var rating: Double
    /// Uncertainty (Glicko-style RD). High = we know little, so we move faster.
    public var deviation: Double
    /// Per-theme offset from overall rating. Negative = weaker at that theme.
    public var themeOffsets: [String: Double]
    public var themeAttempts: [String: Int]

    public init(rating: Double, deviation: Double = 200,
                themeOffsets: [String: Double] = [:], themeAttempts: [String: Int] = [:]) {
        self.rating = rating; self.deviation = deviation
        self.themeOffsets = themeOffsets; self.themeAttempts = themeAttempts
    }
}

public struct PuzzleDescriptor: Identifiable, Equatable, Sendable {
    public let id: String
    public let rating: Double
    public let themes: [String]
    public let expectedSeconds: Double
    public init(id: String, rating: Double, themes: [String], expectedSeconds: Double = 30) {
        self.id = id; self.rating = rating; self.themes = themes; self.expectedSeconds = expectedSeconds
    }
}

public struct PuzzleAttempt: Sendable {
    public let puzzle: PuzzleDescriptor
    public let solved: Bool
    public let wrongMoves: Int
    public let hintsUsed: Int
    public let solveSeconds: Double
    public init(puzzle: PuzzleDescriptor, solved: Bool, wrongMoves: Int = 0,
                hintsUsed: Int = 0, solveSeconds: Double) {
        self.puzzle = puzzle; self.solved = solved; self.wrongMoves = wrongMoves
        self.hintsUsed = hintsUsed; self.solveSeconds = solveSeconds
    }
}

public struct AdaptiveConfig: Sendable {
    public var minRating = 400.0, maxRating = 2800.0
    public var minDeviation = 60.0, maxDeviation = 350.0
    public var maxDeltaPerPuzzle = 40.0      // hard cap on rating movement per puzzle
    public var maxStepUp = 120.0             // max increase in puzzle rating between consecutive puzzles
    public var floorBelowRating = 300.0      // never serve puzzles more than this below skill
    public var ceilingAboveRating = 150.0    // never serve puzzles more than this above skill
    public var warmupOffset = -250.0
    public var targetSigma = 60.0
    public init() {}
}

// MARK: - Engine

/// Elo/Glicko-inspired estimator. See ARCHITECTURE.md section 4 for the rationale.
public struct AdaptiveEngine: Sendable {
    public let config: AdaptiveConfig
    public init(config: AdaptiveConfig = .init()) { self.config = config }

    /// Probability the user solves a puzzle cleanly (standard Elo logistic).
    public func expectedScore(userRating: Double, puzzleRating: Double) -> Double {
        1.0 / (1.0 + pow(10.0, (puzzleRating - userRating) / 400.0))
    }

    /// Converts an attempt into a score in [0,1]. Unaided, clean, on-pace = 1.
    public func score(for a: PuzzleAttempt) -> Double {
        guard a.solved else { return 0 }
        var s = 1.0
        s -= min(0.5, Double(a.wrongMoves) * 0.2)
        s -= min(0.4, Double(a.hintsUsed) * 0.25)
        let ratio = a.solveSeconds / max(a.puzzle.expectedSeconds, 5)
        if ratio > 2 { s -= min(0.2, (ratio - 2) * 0.1) }   // slow, but never punished harshly
        return max(0.1, s)                                    // a solve always counts for something
    }

    func kFactor(deviation: Double) -> Double {
        let t = (deviation - config.minDeviation) / (config.maxDeviation - config.minDeviation)
        return 12 + 36 * min(1, max(0, t))                    // 12 (confident) ... 48 (new user)
    }

    public func updated(_ skill: SkillEstimate, after a: PuzzleAttempt) -> SkillEstimate {
        var n = skill
        let s = score(for: a)
        let k = kFactor(deviation: skill.deviation)

        // Additive model: expected performance = overall rating + the average effect of this
        // puzzle's themes. Both the overall rating and the theme effects learn from the same
        // residual, so weakness in one theme shows up as a negative offset while the overall
        // rating stays put (and failing a theme you're already weak at costs less overall).
        let offsets = a.puzzle.themes.map { skill.themeOffsets[$0] ?? 0 }
        let themeEffect = offsets.isEmpty ? 0 : offsets.reduce(0, +) / Double(offsets.count)
        let e = expectedScore(userRating: skill.rating + themeEffect, puzzleRating: a.puzzle.rating)
        let residual = s - e

        var delta = k * residual
        // One lucky solve of a much harder puzzle is weak evidence.
        if a.puzzle.rating - skill.rating > 300 && delta > 0 { delta *= 0.5 }
        delta = max(-config.maxDeltaPerPuzzle, min(config.maxDeltaPerPuzzle, delta))

        n.rating = max(config.minRating, min(config.maxRating, skill.rating + delta))
        n.deviation = max(config.minDeviation, skill.deviation * 0.97)

        // Themes learn at half speed, are capped per step, and decay slightly toward zero so a
        // few bad mornings can't pin a theme at the limit.
        let themeStep = max(-20, min(20, 0.5 * k * residual))
        for theme in a.puzzle.themes {
            let off = skill.themeOffsets[theme] ?? 0
            n.themeOffsets[theme] = max(-200, min(200, off * 0.98 + themeStep))
            n.themeAttempts[theme, default: 0] += 1
        }
        return n
    }

    /// Uncertainty grows while the user is away, so the first sessions back re-calibrate quickly.
    public func decayed(_ skill: SkillEstimate, inactiveDays: Int) -> SkillEstimate {
        var n = skill
        n.deviation = min(config.maxDeviation, sqrt(pow(skill.deviation, 2) + Double(max(0, inactiveDays)) * 25))
        return n
    }

    /// Difficulty target for puzzle `index` (0-based) of `total` in a session.
    public func targetRating(skill: SkillEstimate, index: Int, total: Int,
                             mode: MorningDifficulty, previousPuzzleRating: Double?) -> Double {
        var target: Double
        if index == 0 {
            target = skill.rating + config.warmupOffset
        } else {
            let progress = total > 2 ? Double(index - 1) / Double(total - 2) : 1
            target = skill.rating + mode.baseOffset + mode.rampOffset * min(1, max(0, progress))
        }
        target = min(target, skill.rating + config.ceilingAboveRating)
        target = max(target, skill.rating - config.floorBelowRating)
        if let prev = previousPuzzleRating { target = min(target, prev + config.maxStepUp) }
        return target
    }

    public func nextPuzzle<G: RandomNumberGenerator>(
        from candidates: [PuzzleDescriptor], skill: SkillEstimate, target: Double,
        recentIDs: Set<String> = [], using rng: inout G
    ) -> PuzzleDescriptor? {
        let pool = candidates.filter { !recentIDs.contains($0.id) }
        guard !pool.isEmpty else { return nil }
        let weights: [Double] = pool.map { p in
            let z = (p.rating - target) / config.targetSigma
            let offs = p.themes.compactMap { skill.themeOffsets[$0] }
            let mean = offs.isEmpty ? 0 : offs.reduce(0, +) / Double(offs.count)
            let themeWeight = min(1.6, max(0.5, exp(-mean / 150)))   // weaker themes appear more often
            return exp(-0.5 * z * z) * themeWeight
        }
        let total = weights.reduce(0, +)
        guard total > 1e-9 else { return pool.min { abs($0.rating - target) < abs($1.rating - target) } }
        var r = Double.random(in: 0..<total, using: &rng)
        for (p, w) in zip(pool, weights) { r -= w; if r <= 0 { return p } }
        return pool.last
    }
}
