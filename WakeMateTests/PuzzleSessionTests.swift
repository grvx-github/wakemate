import XCTest
@testable import WakeMate

/// Stub rules: every move is legal except "illegal"; "mate" is checkmate. Real tests should
/// also run against the ChessKit adapter with actual Lichess puzzles.
struct StubPosition: ChessPosition {
    var history: [String] = []
    func isLegal(_ uci: String) -> Bool { uci != "illegal" }
    func playing(_ uci: String) -> StubPosition { var c = self; c.history.append(uci); return c }
    var isCheckmate: Bool { history.last == "mate" }
}

final class PuzzleSessionTests: XCTestCase {
    func testCorrectLineSolves() {
        var s = PuzzleSession(start: StubPosition(), moves: ["setup", "a", "reply", "b"])
        XCTAssertEqual(s.submit("a"), .correct(opponentReply: "reply"))
        XCTAssertEqual(s.submit("b"), .solved)
        XCTAssertTrue(s.isSolved)
    }
    func testWrongMoveCountsAndDoesNotAdvance() {
        var s = PuzzleSession(start: StubPosition(), moves: ["setup", "a", "reply", "b"])
        XCTAssertEqual(s.submit("x"), .incorrect)
        XCTAssertEqual(s.wrongMoves, 1)
        XCTAssertEqual(s.submit("a"), .correct(opponentReply: "reply"))
    }
    func testIllegalMoveIsNotAMistake() {
        var s = PuzzleSession(start: StubPosition(), moves: ["setup", "a"])
        XCTAssertEqual(s.submit("illegal"), .illegal)
        XCTAssertEqual(s.wrongMoves, 0)
    }
    func testAlternativeMateAccepted() {
        var s = PuzzleSession(start: StubPosition(), moves: ["setup", "a", "reply", "b"])
        XCTAssertEqual(s.submit("mate"), .solved)
    }
    func testHintCounts() {
        var s = PuzzleSession(start: StubPosition(), moves: ["setup", "e2e4"])
        XCTAssertEqual(s.hint(), "e2")
        XCTAssertEqual(s.hintsUsed, 1)
    }
}
