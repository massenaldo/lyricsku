import XCTest
@testable import LyricsCore

final class LyricsCacheTests: XCTestCase {
    var dir: URL!
    var cache: LyricsCache!
    let key = SongKey(title: "Midnight Signal", artist: "Dummy Artist", album: "Test Pattern")
    let record = LRCLIBRecord(id: 1, trackName: "Midnight Signal", duration: 200, syncedLyrics: "[00:01.00] Invented")

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LyricsCacheTests-\(UUID().uuidString)/lrclib", isDirectory: true)
        cache = LyricsCache(directory: dir)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir.deletingLastPathComponent())
    }

    func testMissIsNil() {
        XCTAssertNil(cache.load(key))
    }

    func testStoreThenLoadRoundTrip() throws {
        let fetched = Date(timeIntervalSince1970: 1_800_000_000)
        try cache.store(record, for: key, fetchedAt: fetched)
        let entry = try XCTUnwrap(cache.load(key))
        XCTAssertEqual(entry.record, record)
        XCTAssertEqual(entry.fetchedAt, fetched)
    }

    func testOldEntryIsStillAHit() throws {
        try cache.store(record, for: key, fetchedAt: Date(timeIntervalSince1970: 0))
        XCTAssertNotNil(cache.load(key))
    }

    func testFileNameIsSlugPlusHash() {
        let name = key.cacheFileName
        XCTAssertTrue(name.hasPrefix("dummy-artist-midnight-signal-test-pattern-"))
        XCTAssertTrue(name.hasSuffix(".json"))
        let hash = name.dropFirst("dummy-artist-midnight-signal-test-pattern-".count).dropLast(5)
        XCTAssertEqual(hash.count, 16)
        XCTAssertEqual(String(hash), key.hash64)
    }

    func testFNV1aKnownValues() {
        // FNV-1a 64 test vectors: "" and "a".
        XCTAssertEqual(SongKey(title: "", artist: "", album: "").id, "||")
        XCTAssertEqual(fnv("") , "cbf29ce484222325")
        XCTAssertEqual(fnv("a"), "af63dc4c8601ec8c")
    }

    private func fnv(_ s: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01b3 }
        let hex = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    func testPathTraversalTitleStaysInsideDirectory() throws {
        let evil = SongKey(title: "../../etc/x", artist: "../..", album: "/tmp/y")
        XCTAssertFalse(evil.cacheFileName.contains("/"))
        XCTAssertFalse(evil.cacheFileName.contains(".."))
        try cache.store(record, for: evil, fetchedAt: Date())
        let url = cache.fileURL(for: evil).standardizedFileURL
        XCTAssertEqual(url.deletingLastPathComponent().path, dir.standardizedFileURL.path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testSlugIsCappedAtSixtyCharacters() {
        let long = SongKey(title: String(repeating: "verylongtitle ", count: 20), artist: "x")
        XCTAssertLessThanOrEqual(long.slug.count, 60)
        XCTAssertFalse(long.slug.hasSuffix("-"))
    }

    func testNonASCIITitleStillGetsAName() {
        let k = SongKey(title: "夜の信号", artist: "ダミー")
        XCTAssertEqual(k.cacheFileName, "\(k.hash64).json")
    }

    func testDifferentSongsDifferentFiles() {
        let other = SongKey(title: "Midnight Signal (Live)", artist: "Dummy Artist", album: "Test Pattern")
        XCTAssertNotEqual(key.cacheFileName, other.cacheFileName)
    }

    func testKeyIgnoresCaseAndExtraSpaces() {
        XCTAssertEqual(SongKey(title: "  Midnight   SIGNAL ", artist: "dummy artist", album: "Test Pattern"), key)
    }

    func testWriteLeavesNoTempFiles() throws {
        try cache.store(record, for: key, fetchedAt: Date())
        try cache.store(record, for: key, fetchedAt: Date())
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(files, [key.cacheFileName])
    }

    func testCorruptFileIsAMiss() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: cache.fileURL(for: key))
        XCTAssertNil(cache.load(key))
    }
}
