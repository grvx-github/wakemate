import Foundation

public enum RatingCategory: String, CaseIterable, Codable, Sendable { case rapid, blitz, bullet }

public enum ChessComError: Error, Equatable {
    case notFound
    case rateLimited(retryAfter: TimeInterval?)
    case unavailable
    case decoding
}

public struct ChessComProfile: Decodable, Equatable, Sendable {
    public let username: String
    public let name: String?
    public let avatar: URL?
    public let country: String?
    public let url: URL?
    public let joined: Int?
    public let status: String?
}

public struct ChessComStats: Decodable, Equatable, Sendable {
    public struct Mode: Decodable, Equatable, Sendable {
        public struct Last: Decodable, Equatable, Sendable { public let rating: Int }
        public let last: Last?
    }
    public struct Tactics: Decodable, Equatable, Sendable {
        public struct Point: Decodable, Equatable, Sendable { public let rating: Int }
        public let highest: Point?
        public let lowest: Point?
    }
    public let chessRapid: Mode?
    public let chessBlitz: Mode?
    public let chessBullet: Mode?
    public let tactics: Tactics?

    public func rating(for c: RatingCategory) -> Int? {
        switch c {
        case .rapid: return chessRapid?.last?.rating
        case .blitz: return chessBlitz?.last?.rating
        case .bullet: return chessBullet?.last?.rating
        }
    }
}

public protocol ChessComServing: Sendable {
    func profile(username: String) async throws -> ChessComProfile
    func stats(username: String) async throws -> ChessComStats
}

public protocol HTTPFetching: Sendable {
    func fetch(_ request: URLRequest) async throws -> (Data, URLResponse)
}
extension URLSession: HTTPFetching {
    public func fetch(_ request: URLRequest) async throws -> (Data, URLResponse) { try await data(for: request) }
}

/// Chess.com Published-Data API. No auth. Usernames must be lowercase in the URL.
/// Limits: unauthenticated, rate-limited (HTTP 429), cached upstream; keep requests serial.
public struct ChessComClient: ChessComServing {
    private let transport: HTTPFetching
    private let userAgent: String
    private let base = "https://api.chess.com/pub/player/"

    public init(transport: HTTPFetching = URLSession.shared,
                userAgent: String = "WakeMate/1.0 (set a contact email here)") {
        self.transport = transport; self.userAgent = userAgent
    }

    public func profile(username: String) async throws -> ChessComProfile { try await get(username, "") }
    public func stats(username: String) async throws -> ChessComStats { try await get(username, "/stats") }

    private func get<T: Decodable>(_ username: String, _ path: String) async throws -> T {
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !name.isEmpty,
              let enc = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: base + enc + path) else { throw ChessComError.notFound }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data, response: URLResponse
        do { (data, response) = try await transport.fetch(req) } catch { throw ChessComError.unavailable }
        guard let http = response as? HTTPURLResponse else { throw ChessComError.unavailable }
        switch http.statusCode {
        case 200:
            let d = JSONDecoder(); d.keyDecodingStrategy = .convertFromSnakeCase
            do { return try d.decode(T.self, from: data) } catch { throw ChessComError.decoding }
        case 404: throw ChessComError.notFound
        case 429: throw ChessComError.rateLimited(retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init))
        default: throw ChessComError.unavailable
        }
    }
}

/// Seeds the skill estimate. Game rating is NOT puzzle strength, so we start with high
/// uncertainty and let the first few puzzles correct it quickly.
public enum SkillSeeder {
    public static func seed(rating: Int) -> SkillEstimate {
        SkillEstimate(rating: Double(min(max(rating, 400), 2800)), deviation: 250)
    }
}
