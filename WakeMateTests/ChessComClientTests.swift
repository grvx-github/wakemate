import XCTest
@testable import WakeMate

private struct StubTransport: HTTPFetching {
    var status: Int; var body: String; var headers: [String: String] = [:]
    func fetch(_ r: URLRequest) async throws -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: r.url!, statusCode: status, httpVersion: nil, headerFields: headers)!)
    }
}

final class ChessComClientTests: XCTestCase {
    // Fixture mirrors the documented shape of /pub/player/{u}/stats.
    let statsJSON = #"{"chess_rapid":{"last":{"rating":1012,"date":1,"rd":50}},"chess_blitz":{"last":{"rating":940}},"tactics":{"highest":{"rating":1500},"lowest":{"rating":700}}}"#

    func testStatsDecode() async throws {
        let c = ChessComClient(transport: StubTransport(status: 200, body: statsJSON))
        let s = try await c.stats(username: "Someone")
        XCTAssertEqual(s.rating(for: .rapid), 1012)
        XCTAssertNil(s.rating(for: .bullet))
        XCTAssertEqual(s.tactics?.highest?.rating, 1500)
    }
    func testNotFound() async {
        let c = ChessComClient(transport: StubTransport(status: 404, body: "{}"))
        do { _ = try await c.profile(username: "x"); XCTFail() } catch { XCTAssertEqual(error as? ChessComError, .notFound) }
    }
    func testRateLimit() async {
        let c = ChessComClient(transport: StubTransport(status: 429, body: "", headers: ["Retry-After": "12"]))
        do { _ = try await c.profile(username: "x"); XCTFail() } catch { XCTAssertEqual(error as? ChessComError, .rateLimited(retryAfter: 12)) }
    }
    func testBadJSON() async {
        let c = ChessComClient(transport: StubTransport(status: 200, body: "[]"))
        do { _ = try await c.stats(username: "x"); XCTFail() } catch { XCTAssertEqual(error as? ChessComError, .decoding) }
    }
    func testSeedClampsAndIsUncertain() {
        let s = SkillSeeder.seed(rating: 3500)
        XCTAssertEqual(s.rating, 2800); XCTAssertGreaterThanOrEqual(s.deviation, 200)
    }
}
