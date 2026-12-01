import ChessKit

/// Adapter from the ChessKit package (SPM: https://github.com/chesskit-app/chesskit-swift)
/// to our `ChessPosition` protocol. Value semantics are kept by storing the FEN and
/// rebuilding a `Board` per operation, which is cheap for puzzle-sized work.
///
/// VERIFY ON FIRST BUILD (written from ChessKit's README, not compiled):
///  - `Square(stringLiteral:)` (README shows Square built from string literals like "e5")
///  - `Board.completePromotion(of:to:)` for promotions
public struct ChessKitPosition: ChessPosition {
    public let fen: String

    public init?(fen: String) {
        guard Position(fen: fen) != nil else { return nil }
        self.fen = fen
    }
    private init(unchecked fen: String) { self.fen = fen }

    private func makeBoard() -> Board? { Position(fen: fen).map { Board(position: $0) } }

    private static func parse(_ uci: String) -> (from: Square, to: Square, promotion: Piece.Kind?)? {
        let c = Array(uci)
        guard c.count == 4 || c.count == 5 else { return nil }
        let promo: Piece.Kind?
        if c.count == 5 {
            switch c[4] {
            case "q": promo = .queen
            case "r": promo = .rook
            case "b": promo = .bishop
            case "n": promo = .knight
            default: return nil
            }
        } else { promo = nil }
        return (Square(stringLiteral: String(c[0...1])), Square(stringLiteral: String(c[2...3])), promo)
    }

    public func isLegal(_ uci: String) -> Bool {
        guard let board = makeBoard(), let m = Self.parse(uci) else { return false }
        return board.canMove(pieceAt: m.from, to: m.to)
    }

    public func playing(_ uci: String) -> ChessKitPosition {
        guard let board = makeBoard(), let m = Self.parse(uci),
              let move = board.move(pieceAt: m.from, to: m.to) else { return self }
        if let kind = m.promotion { _ = board.completePromotion(of: move, to: kind) }
        return ChessKitPosition(unchecked: board.position.fen)
    }

    public var isCheckmate: Bool {
        guard let board = makeBoard() else { return false }
        if case .checkmate = board.state { return true }
        return false
    }
}
