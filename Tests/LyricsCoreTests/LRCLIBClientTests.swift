import XCTest
@testable import LyricsCore

final class LRCLIBClientTests: XCTestCase {
    let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
    var client: LRCLIBClient!

    override func setUpWithError() throws {
        StubURLProtocol.reset()
        let now = fixedNow
        client = LRCLIBClient(session: StubURLProtocol.session(), now: { now })
    }

    let song = Song(title: "Midnight Signal", artist: "Dummy Artist", album: "Test Pattern", duration: 199.6)

    func testGetQueryStringAndHeaders() async throws {
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        _ = try await client.get(song)
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(
            request.url?.absoluteString,
            "https://lrclib.net/api/get?track_name=Midnight%20Signal&artist_name=Dummy%20Artist&album_name=Test%20Pattern&duration=200"
        )
        XCTAssertEqual(request.value(forHTTPHeaderField: "User-Agent"),
                       "LyricsKu/0.1.0 (https://github.com/massenaldo/lyricsku)")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.timeoutInterval, 10)
    }

    func testRequestsHaveNoEmailAnywhere() async throws {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        _ = try await client.get(song)
        _ = try await client.search(title: song.title, artist: song.artist)
        for request in StubURLProtocol.requests {
            XCTAssertFalse(request.url?.absoluteString.contains("@") ?? true)
            for (_, value) in request.allHTTPHeaderFields ?? [:] {
                XCTAssertFalse(value.contains("@"))
            }
        }
    }

    func testDurationLeftOutWhenUnknownAndAlbumWhenEmpty() async throws {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        _ = try await client.get(Song(title: "Neon Rain", artist: "Dummy Artist"))
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.query,
                       "track_name=Neon%20Rain&artist_name=Dummy%20Artist")
    }

    func testSpecialCharactersArePercentEncoded() async throws {
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        _ = try await client.search(title: "Rock & Roll + More = Fun/?", artist: "Café Ünïcode")
        XCTAssertEqual(
            StubURLProtocol.requests.first?.url?.query,
            "track_name=Rock%20%26%20Roll%20%2B%20More%20%3D%20Fun%2F%3F&artist_name=Caf%C3%A9%20%C3%9Cn%C3%AFcode"
        )
    }

    func testSearchQueryHasOnlyTitleAndArtist() async throws {
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        _ = try await client.search(title: "Neon Rain", artist: "Dummy Artist")
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/search")
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.query,
                       "track_name=Neon%20Rain&artist_name=Dummy%20Artist")
    }

    func testGet200DecodesRecord() async throws {
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        let record = try await client.get(song)
        XCTAssertEqual(record?.id, 101)
        XCTAssertEqual(record?.hasSynced, true)
    }

    func testGet404IsNil() async throws {
        StubURLProtocol.enqueue("/api/get", status: 404, json: #"{"code":404}"#)
        let record = try await client.get(song)
        XCTAssertNil(record)
    }

    func testTimeoutIsUnreachable() async {
        StubURLProtocol.enqueue("/api/get", .failure(.timedOut))
        do {
            _ = try await client.get(song)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? LRCLIBError, .unreachable(retryAfter: nil))
        }
    }

    func testServerErrorIsUnreachable() async {
        StubURLProtocol.enqueue("/api/search", status: 503, json: "")
        do {
            _ = try await client.search(title: "a", artist: "b")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? LRCLIBError, .unreachable(retryAfter: nil))
        }
    }

    func testRateLimitPassesRetryAfter() async {
        StubURLProtocol.enqueue("/api/get", status: 429, json: "", headers: ["Retry-After": "120"])
        do {
            _ = try await client.get(song)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? LRCLIBError, .unreachable(retryAfter: 120))
        }
    }

    func testBadJSONSearchIsEmpty() async throws {
        StubURLProtocol.enqueue("/api/search", status: 200, json: "not json")
        let results = try await client.search(title: "a", artist: "b")
        XCTAssertEqual(results, [])
    }

    func testWholeSecondsRounding() {
        XCTAssertEqual(LRCLIBClient.wholeSeconds(199.4), 199)
        XCTAssertEqual(LRCLIBClient.wholeSeconds(199.5), 200)
        XCTAssertNil(LRCLIBClient.wholeSeconds(0))
        XCTAssertNil(LRCLIBClient.wholeSeconds(nil))
        XCTAssertNil(LRCLIBClient.wholeSeconds(.nan))
    }
}
