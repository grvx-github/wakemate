import Foundation

/// Adapter point for a real rules engine (e.g. the ChessKit Swift package).
/// Moves are UCI strings ("e2e4", "e7e8q"). Do NOT hand-write chess rules here.
public protocol ChessPosition: Sendable {
    func isLegal(_ uci: String) -> Bool
    func playing(_ uci: String) -> Self
    var isCheckmate: Bool { get }
}

public enum MoveVerdict: Equatable, Sendable {
    case illegal
    case incorrect
    case correct(opponentReply: String)
    case solved
}

/// Lichess puzzle format: `moves[0]` is the opponent's move that creates the puzzle;
/// the player then moves on odd indices. Any move that delivers mate is accepted
/// even if it differs from the stored line (matches Lichess behaviour).
public struct PuzzleSession<P: ChessPosition>: Sendable {
    public private(set) var position: P
    private let solution: [String]
    private var index = 0
    public private(set) var wrongMoves = 0
    public private(set) var hintsUsed = 0

    public init(start: P, moves: [String]) {
        precondition(moves.count >= 2, "A puzzle needs a setup move and at least one solution move")
        self.position = start.playing(moves[0])
        self.solution = Array(moves.dropFirst())
    }

    public var isSolved: Bool { index >= solution.count }

    /// Returns the origin square of the expected move. Costs a hint.
    public mutating func hint() -> String? {
        guard !isSolved else { return nil }
        hintsUsed += 1
        return String(solution[index].prefix(2))
    }

    public mutating func submit(_ uci: String) -> MoveVerdict {
        guard !isSolved, position.isLegal(uci) else { return .illegal }
        let after = position.playing(uci)
        guard uci == solution[index] || after.isCheckmate else {
            wrongMoves += 1
            return .incorrect
        }
        position = after
        index = after.isCheckmate ? solution.count : index + 1
        if isSolved { return .solved }
        let reply = solution[index]
        position = position.playing(reply)
        index += 1
        return isSolved ? .solved : .correct(opponentReply: reply)
    }
}
