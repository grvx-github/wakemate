import XCTest
@testable import WakeMate

final class AdaptiveEngineTests: XCTestCase {
    let engine = AdaptiveEngine()
    func puzzle(_ r: Double, _ themes: [String] = ["fork"]) -> PuzzleDescriptor {
        .init(id: "p\(r)", rating: r, themes: themes, expectedSeconds: 30)
    }

    func testFastCleanSolvesRaiseRatingGradually() {
        var s = SkillEstimate(rating: 1000)
        for _ in 0..<5 { s = engine.updated(s, after: .init(puzzle: puzzle(1000), solved: true, solveSeconds: 15)) }
        XCTAssertGreaterThan(s.rating, 1000)
        XCTAssertLessThan(s.rating, 1000 + 5 * 40)
    }

    func testRepeatedFailuresLowerRating() {
        var s = SkillEstimate(rating: 1200)
        for _ in 0..<4 { s = engine.updated(s, after: .init(puzzle: puzzle(1200), solved: false, solveSeconds: 60)) }
        XCTAssertLessThan(s.rating, 1200)
    }

    func testLuckySolveOfMuchHarderPuzzleIsCapped() {
        let s = SkillEstimate(rating: 1000, deviation: 350)
        let n = engine.updated(s, after: .init(puzzle: puzzle(1800), solved: true, solveSeconds: 10))
        XCTAssertLessThanOrEqual(n.rating - s.rating, 40)
    }

    func testHintsAndMistakesReduceScore() {
        let clean = engine.score(for: .init(puzzle: puzzle(1000), solved: true, solveSeconds: 10))
        let aided = engine.score(for: .init(puzzle: puzzle(1000), solved: true, wrongMoves: 1, hintsUsed: 1, solveSeconds: 10))
        XCTAssertGreaterThan(clean, aided)
        XCTAssertGreaterThan(aided, 0)
    }

    /// Fails forks, solves mates: forks should read as weak and mates as strong,
    /// while the overall rating stays roughly where it started.
    func testThemeOffsetsSeparateWeakFromStrong() {
        var s = SkillEstimate(rating: 1000)
        for _ in 0..<8 {
            s = engine.updated(s, after: .init(puzzle: puzzle(1000, ["fork"]), solved: false, solveSeconds: 60))
            s = engine.updated(s, after: .init(puzzle: puzzle(1000, ["mateIn1"]), solved: true, solveSeconds: 10))
        }
        XCTAssertLessThan(s.themeOffsets["fork"] ?? 0, 0)
        XCTAssertGreaterThan(s.themeOffsets["mateIn1"] ?? 0, 0)
        XCTAssertEqual(s.rating, 1000, accuracy: 60)
    }

    func testRepeatedFailureInOneThemeAlsoMarksItWeak() {
        var s = SkillEstimate(rating: 1000)
        for _ in 0..<6 { s = engine.updated(s, after: .init(puzzle: puzzle(1000, ["fork"]), solved: false, solveSeconds: 60)) }
        XCTAssertLessThan(s.themeOffsets["fork"] ?? 0, 0)
    }

    func testTargetWarmupThenRampWithStepCap() {
        let s = SkillEstimate(rating: 1000)
        let warm = engine.targetRating(skill: s, index: 0, total: 5, mode: .balanced, previousPuzzleRating: nil)
        XCTAssertEqual(warm, 750)
        let next = engine.targetRating(skill: s, index: 1, total: 5, mode: .sharp, previousPuzzleRating: 750)
        XCTAssertLessThanOrEqual(next, 750 + 120)
    }

    func testSelectionStaysNearTarget() {
        var rng = SystemRandomNumberGenerator()
        let pool = stride(from: 600.0, through: 1800.0, by: 25).map { puzzle($0) }
        let s = SkillEstimate(rating: 1000)
        for _ in 0..<50 {
            let p = engine.nextPuzzle(from: pool, skill: s, target: 950, using: &rng)!
            XCTAssertLessThan(abs(p.rating - 950), 300)
        }
    }

    func testDecayRaisesUncertainty() {
        let s = SkillEstimate(rating: 1000, deviation: 80)
        XCTAssertGreaterThan(engine.decayed(s, inactiveDays: 30).deviation, 80)
    }
}
