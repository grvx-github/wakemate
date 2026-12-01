import XCTest
@testable import WakeMate

final class PuzzleDataTests: XCTestCase {
    func testCSVParsesSamples() {
        let p = SamplePuzzles.all
        XCTAssertEqual(p.count, 2)
        XCTAssertEqual(p[1].moves.count, 4)
        XCTAssertTrue(p[0].themes.contains("mateIn1"))
    }
    func testCSVSkipsMalformedRows() {
        XCTAssertTrue(LichessCSVParser.parse("a,b,c\nx,y,z,notanumber,1,1,1,t,,").isEmpty)
    }

    /// Runs the hand-authored puzzles through the REAL chess engine, which also verifies
    /// that my solution lines are legal and end as intended.
    func testSamplePuzzlesSolveOnRealEngine() throws {
        for puzzle in SamplePuzzles.all {
            let start = try XCTUnwrap(ChessKitPosition(fen: puzzle.fen), puzzle.id)
            var s = PuzzleSession(start: start, moves: puzzle.moves)
            var verdict: MoveVerdict = .illegal
            for i in stride(from: 1, to: puzzle.moves.count, by: 2) { verdict = s.submit(puzzle.moves[i]) }
            XCTAssertEqual(verdict, .solved, puzzle.id)
        }
    }
    func testWrongMoveIsRejectedOnRealEngine() throws {
        let p = SamplePuzzles.all[0]
        var s = PuzzleSession(start: try XCTUnwrap(ChessKitPosition(fen: p.fen)), moves: p.moves)
        XCTAssertEqual(s.submit("e1e2"), .incorrect)
        XCTAssertEqual(s.submit("e1d2"), .illegal)
    }
}
