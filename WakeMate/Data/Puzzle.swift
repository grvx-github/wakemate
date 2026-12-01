import Foundation

public struct Puzzle: Identifiable, Equatable, Sendable, Codable {
    public let id: String
    public let fen: String            // position BEFORE the opponent's setup move
    public let moves: [String]        // UCI; moves[0] is the opponent's setup move
    public let rating: Double
    public let themes: [String]
    public let source: String
    public let license: String

    public var playerMoveCount: Int { moves.count / 2 }
    /// Rough estimate: 10 s to read the position plus 12 s per player move.
    public var expectedSeconds: Double { 10 + 12 * Double(max(1, playerMoveCount)) }
    public var descriptor: PuzzleDescriptor {
        .init(id: id, rating: rating, themes: themes, expectedSeconds: expectedSeconds)
    }
}

public protocol PuzzleProviding: Sendable {
    func puzzles(in range: ClosedRange<Double>) async throws -> [Puzzle]
    /// Used by history/review to re-open a puzzle by id.
    func puzzle(id: String) async -> Puzzle?
}
public extension PuzzleProviding { func puzzle(id: String) async -> Puzzle? { nil } }

/// Parses the Lichess puzzle CSV (CC0): database.lichess.org/#puzzles
/// Columns: PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags
public enum LichessCSVParser {
    public static func parse(_ csv: String, source: String = "Lichess puzzle database",
                             license: String = "CC0") -> [Puzzle] {
        csv.split(whereSeparator: \.isNewline).compactMap { line in
            if line.hasPrefix("PuzzleId") { return nil }
            let f = line.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 8, let rating = Double(f[3]) else { return nil }
            let moves = f[2].split(separator: " ").map(String.init)
            guard moves.count >= 2 else { return nil }
            return Puzzle(id: f[0], fen: f[1], moves: moves, rating: rating,
                          themes: f[7].split(separator: " ").map(String.init),
                          source: source, license: license)
        }
    }
}

/// Hand-authored sample so the app runs with zero setup. Two puzzles is NOT enough for real
/// use: import a filtered Lichess subset (see CSVPuzzleProvider).
public enum SamplePuzzles {
    public static let csv = """
    PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags
    wm0001,6k1/p4ppp/8/8/8/8/5PPP/4R1K1 b - - 0 1,a7a6 e1e8,800,100,90,1000,backRankMate mate mateIn1 short,,
    wm0002,r3k3/6pp/8/1N6/8/8/5PPP/6K1 b - - 0 1,h7h6 b5c7 e8d7 c7a8,1000,100,90,1000,fork advantage short,,
    """
    public static let all: [Puzzle] = LichessCSVParser.parse(
        csv, source: "WakeMate sample (hand-authored)", license: "Project-owned")
}

/// Loads `puzzles.csv` from the app bundle (drop a Lichess subset in) and falls back to the sample.
public actor CSVPuzzleProvider: PuzzleProviding {
    private var cache: [Puzzle]?
    private let bundle: Bundle
    private let resource: String
    public init(bundle: Bundle = .main, resource: String = "puzzles") {
        self.bundle = bundle; self.resource = resource
    }

    public func puzzles(in range: ClosedRange<Double>) async throws -> [Puzzle] {
        let all = load()
        let inRange = all.filter { range.contains($0.rating) }
        if !inRange.isEmpty { return Array(inRange.prefix(400)) }
        let mid = (range.lowerBound + range.upperBound) / 2
        return Array(all.sorted { abs($0.rating - mid) < abs($1.rating - mid) }.prefix(20))
    }

    public func puzzle(id: String) async -> Puzzle? { load().first { $0.id == id } }

    private func load() -> [Puzzle] {
        if let cache { return cache }
        var parsed: [Puzzle] = []
        if let url = bundle.url(forResource: resource, withExtension: "csv"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            parsed = LichessCSVParser.parse(text)
        }
        if parsed.isEmpty { parsed = SamplePuzzles.all }
        cache = parsed
        return parsed
    }
}
