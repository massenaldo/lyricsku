import XCTest
@testable import LyricsCore

final class LyricsServiceTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var dir: URL!
    var service: LyricsService!

    override func setUpWithError() throws {
        StubURLProtocol.reset()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LyricsServiceTests-\(UUID().uuidString)", isDirectory: true)
        service = makeService()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func makeService() -> LyricsService {
        let fixed = now
        return LyricsService(
            client: LRCLIBClient(session: StubURLProtocol.session(), now: { fixed }),
            cache: LyricsCache(directory: dir),
            now: { fixed }
        )
    }

    let midnight = Song(title: "Midnight Signal", artist: "Dummy Artist", album: "Test Pattern", duration: 200)
    let neon = Song(title: "Neon Rain", artist: "Dummy Artist", duration: 210)

    // MARK: Results

    func testSyncedRecord() async {
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        let result = await service.lookup(midnight)
        guard case .synced(let lrc) = result else { return XCTFail("got \(result)") }
        XCTAssertTrue(lrc.hasPrefix("[00:12.50]"))
    }

    func testPlainOnlyIsNotTimed() async {
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "plain_only")
        let result = await service.lookup(midnight)
        guard case .notTimed = result else { return XCTFail("got \(result)") }
    }

    func testInstrumental() async {
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "instrumental")
        let result = await service.lookup(midnight)
        XCTAssertEqual(result, .instrumental)
    }

    // MARK: Lookup order

    func testNotFoundGoesToSearchAndPicksSyncedClosestWithinThreeSeconds() async {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_mixed")
        let result = await service.lookup(neon)
        XCTAssertEqual(result, .synced("[00:01.00] Synced closest"))
        XCTAssertEqual(StubURLProtocol.requests.map { $0.url?.path }, ["/api/get", "/api/search"])
    }

    func testSearchIgnoresSyncedOutsideThreeSeconds() async {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_plain_in_range")
        let result = await service.lookup(Song(title: "Slow Motion", artist: "Dummy Artist", duration: 120))
        XCTAssertEqual(result, .notTimed("Plain in range"))
    }

    func testSearchWithoutDurationPrefersSynced() {
        let records = [
            LRCLIBRecord(id: 1, duration: 100, plainLyrics: "plain"),
            LRCLIBRecord(id: 2, duration: 300, syncedLyrics: "[00:01.00] s"),
        ]
        XCTAssertEqual(LyricsService.best(records, duration: nil)?.id, 2)
    }

    func testGetWithNoLyricsFallsThroughToSearch() async {
        StubURLProtocol.enqueue("/api/get", status: 200, json: #"{"id":9,"instrumental":false}"#)
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_mixed")
        let result = await service.lookup(neon)
        XCTAssertEqual(result, .synced("[00:01.00] Synced closest"))
    }

    func testCleanedTitleIsTriedOnce() async {
        let messy = Song(title: "Neon Rain (Official Video)", artist: "Dummy Artist - Topic", duration: 210)
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        let result = await service.lookup(messy)
        guard case .synced = result else { return XCTFail("got \(result)") }
        let queries = StubURLProtocol.requests.map { $0.url?.query ?? "" }
        XCTAssertEqual(queries.count, 3)
        XCTAssertEqual(queries[2], "track_name=Neon%20Rain&artist_name=Dummy%20Artist&duration=210")
    }

    func testNothingFoundAfterBothTries() async {
        let messy = Song(title: "Neon Rain (Lyrics)", artist: "Dummy Artist", duration: 210)
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        let result = await service.lookup(messy)
        XCTAssertEqual(result, .notFound)
        XCTAssertEqual(StubURLProtocol.requests.count, 4)
    }

    func testCleanTitleIsNotRetried() async {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        let result = await service.lookup(neon)
        XCTAssertEqual(result, .notFound)
        XCTAssertEqual(StubURLProtocol.requests.count, 2)
    }

    // MARK: Cache and memory

    func testCacheHitMakesZeroNetworkCalls() async {
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        _ = await service.lookup(midnight)
        StubURLProtocol.reset()
        let again = await makeService().lookup(midnight) // fresh service, same disk cache
        guard case .synced = again else { return XCTFail("got \(again)") }
        XCTAssertEqual(StubURLProtocol.requests.count, 0)
    }

    func testNotFoundIsRememberedInMemoryOnly() async throws {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 200, fixture: "search_empty")
        _ = await service.lookup(neon)
        StubURLProtocol.reset()

        let second = await service.lookup(neon)
        XCTAssertEqual(second, .notFound)
        XCTAssertEqual(StubURLProtocol.requests.count, 0)

        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        XCTAssertEqual(files, [])

        // A new session asks LRCLIB again.
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        let nextLaunch = await makeService().lookup(neon)
        guard case .synced = nextLaunch else { return XCTFail("got \(nextLaunch)") }
    }

    // MARK: Unreachable and retry

    func testTimeoutIsServiceUnreachableWithThirtySecondRetry() async {
        StubURLProtocol.enqueue("/api/get", .failure(.timedOut))
        let result = await service.lookup(midnight)
        XCTAssertEqual(result, .serviceUnreachable(retryAt: now.addingTimeInterval(30)))
    }

    func testServerErrorIsServiceUnreachable() async {
        StubURLProtocol.enqueue("/api/get", status: 404, json: "{}")
        StubURLProtocol.enqueue("/api/search", status: 502, json: "")
        let result = await service.lookup(neon)
        XCTAssertEqual(result, .serviceUnreachable(retryAt: now.addingTimeInterval(30)))
    }

    func testRateLimitHonoursLongerRetryAfter() async {
        StubURLProtocol.enqueue("/api/get", status: 429, json: "", headers: ["Retry-After": "120"])
        let result = await service.lookup(midnight)
        XCTAssertEqual(result, .serviceUnreachable(retryAt: now.addingTimeInterval(120)))
    }

    func testRateLimitShortRetryAfterStillWaitsThirty() async {
        StubURLProtocol.enqueue("/api/get", status: 429, json: "", headers: ["Retry-After": "5"])
        let result = await service.lookup(midnight)
        XCTAssertEqual(result, .serviceUnreachable(retryAt: now.addingTimeInterval(30)))
    }

    func testUnreachableIsNotCachedOrRemembered() async {
        StubURLProtocol.enqueue("/api/get", .failure(.notConnectedToInternet))
        _ = await service.lookup(midnight)
        StubURLProtocol.enqueue("/api/get", status: 200, fixture: "synced")
        let retry = await service.lookup(midnight)
        guard case .synced = retry else { return XCTFail("got \(retry)") }
    }

    func testRetryPolicy() {
        XCTAssertEqual(RetryPolicy.nextRetry(after: now), now.addingTimeInterval(30))
        XCTAssertEqual(RetryPolicy.nextRetry(after: now, retryAfter: 90), now.addingTimeInterval(90))
        XCTAssertEqual(RetryPolicy.parseRetryAfter("45", now: now), 45)
        XCTAssertNil(RetryPolicy.parseRetryAfter("soon", now: now))
        XCTAssertNil(RetryPolicy.parseRetryAfter(nil, now: now))
    }

    func testRetryAfterHTTPDate() {
        // 1_800_000_000 is Fri, 15 Jan 2027 08:00:00 GMT.
        XCTAssertEqual(RetryPolicy.parseRetryAfter("Fri, 15 Jan 2027 08:01:00 GMT", now: now), 60)
    }
}
