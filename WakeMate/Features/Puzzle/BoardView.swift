import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Display-only FEN reader. All chess RULES live in ChessKit; this only draws pieces.
enum FENBoard {
    static let files = Array("abcdefgh")
    static func pieces(from fen: String) -> [String: Character] {
        var out: [String: Character] = [:]
        let placement = fen.split(separator: " ").first ?? ""
        for (i, rank) in placement.split(separator: "/").enumerated() {
            var file = 0
            for ch in rank {
                if let n = ch.wholeNumberValue { file += n }
                else if file < 8 { out["\(files[file])\(8 - i)"] = ch; file += 1 }
            }
        }
        return out
    }
}

/// Tap-select-tap or drag-and-drop. The player always sits at the bottom
/// (board flips when Black is to move). Pawn promotions auto-queen for speed.
struct BoardView: View {
    let fen: String
    var hintSquare: String?
    var theme: BoardTheme = .sunrise
    var interactive = true
    /// Overrides auto-flip (used by the solution review so the board doesn't flip every move).
    var whiteAtBottom: Bool? = nil
    var onMove: (String) -> Void

    @State private var selected: String?
    @State private var dragFrom: String?
    @State private var dragPoint: CGPoint = .zero

    private var pieces: [String: Character] { FENBoard.pieces(from: fen) }
    private var whiteToMove: Bool { fen.split(separator: " ").dropFirst().first == "w" }
    private var flipped: Bool { whiteAtBottom.map { !$0 } ?? !whiteToMove }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = side / 8
            ZStack(alignment: .topLeading) {
                ForEach(0..<64, id: \.self) { i in
                    squareView(col: i % 8, row: i / 8, cell: cell)
                }
                if let from = dragFrom, let p = pieces[from] {
                    glyph(p, cell: cell).position(dragPoint).allowsHitTesting(false)
                }
            }
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            .gesture(dragGesture(cell: cell), including: interactive ? .all : .none)
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: fen) { selected = nil; dragFrom = nil }
    }

    // MARK: Squares

    private func name(col: Int, row: Int) -> String {
        let flipped = self.flipped
        let file = flipped ? 7 - col : col
        let rank = flipped ? row + 1 : 8 - row
        return "\(FENBoard.files[file])\(rank)"
    }

    private func squareView(col: Int, row: Int, cell: CGFloat) -> some View {
        let sq = name(col: col, row: row)
        let isDark = (col + row) % 2 == 1
        let piece = pieces[sq]
        return ZStack {
            Rectangle().fill(isDark ? theme.dark : theme.light)
            if sq == selected || sq == hintSquare { Rectangle().fill(theme.highlight) }
            if let piece, sq != dragFrom { glyph(piece, cell: cell) }
        }
        .frame(width: cell, height: cell)
        .offset(x: CGFloat(col) * cell, y: CGFloat(row) * cell)
        .accessibilityElement()
        .accessibilityLabel("\(sq), \(piece.map(describe) ?? "empty")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { handleTap(sq) }
    }

    private func glyph(_ p: Character, cell: CGFloat) -> some View {
        let map: [Character: String] = ["k": "♚", "q": "♛", "r": "♜", "b": "♝", "n": "♞", "p": "♟"]
        let g = (map[Character(p.lowercased())] ?? "?") + "\u{FE0E}"     // force text, not emoji, rendering
        return Text(g).font(.system(size: cell * 0.78))
            .foregroundStyle(p.isUppercase ? theme.pieceLight : theme.pieceDark)
            .shadow(color: p.isUppercase ? .black.opacity(0.6) : .white.opacity(0.35), radius: 0.6)
    }

    private func describe(_ p: Character) -> String {
        let names: [Character: String] = ["k": "king", "q": "queen", "r": "rook", "b": "bishop", "n": "knight", "p": "pawn"]
        return (p.isUppercase ? "white " : "black ") + (names[Character(p.lowercased())] ?? "piece")
    }

    // MARK: Interaction

    private func squareAt(_ pt: CGPoint, cell: CGFloat) -> String? {
        let col = Int(pt.x / cell), row = Int(pt.y / cell)
        guard (0..<8).contains(col), (0..<8).contains(row), pt.x >= 0, pt.y >= 0 else { return nil }
        return name(col: col, row: row)
    }

    private func isMovers(_ p: Character) -> Bool { p.isUppercase == whiteToMove }

    private func dragGesture(cell: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                dragPoint = v.location
                if dragFrom == nil, hypot(v.translation.width, v.translation.height) > 8,
                   let start = squareAt(v.startLocation, cell: cell), let p = pieces[start], isMovers(p) {
                    dragFrom = start
                    selected = nil
                }
            }
            .onEnded { v in
                let from = dragFrom
                dragFrom = nil
                guard let end = squareAt(v.location, cell: cell), let start = squareAt(v.startLocation, cell: cell) else { return }
                if let from { if end != from { emit(from, end) } } else { handleTap(start) }
            }
    }

    private func handleTap(_ sq: String) {
        guard interactive else { return }
        if let sel = selected {
            if sel == sq { selected = nil }
            else if let p = pieces[sq], isMovers(p) { selected = sq }
            else { emit(sel, sq); selected = nil }
        } else if let p = pieces[sq], isMovers(p) { selected = sq }
    }

    private func emit(_ from: String, _ to: String) {
        var uci = from + to
        if let p = pieces[from], p.lowercased() == "p", to.hasSuffix(whiteToMove ? "8" : "1") { uci += "q" }
        #if canImport(UIKit)
        if UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        #endif
        onMove(uci)
    }
}
