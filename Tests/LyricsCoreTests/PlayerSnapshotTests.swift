import XCTest
@testable import LyricsCore

private func fixtureURL(_ path: String, file: StaticString = #filePath) -> URL {
    URL(fileURLWithPath: "\(file)").deletingLastPathComponent().appendingPathComponent("Fixtures/\(path)")
}

private func jsFixture(_ name: String) throws -> String {
    try String(contentsOf: fixtureURL("js/\(name).json"), encoding: .utf8)
}

final class PlayerSnapshotTests: XCTestCase {
    struct NotASnapshot: Error {}

    func parsed(_ name: String, file: StaticString = #filePath, line: UInt = #line) throws -> PlayerSnapshot {
        let result = PlayerSnapshot.parse(json: try jsFixture(name))
        guard case .snapshot(let s) = result else {
            XCTFail("\(name): expected a snapshot, got \(result)", file: file, line: line)
            throw NotASnapshot()
        }
        return s
    }

    func testNormal() throws {
        let s = try parsed("normal")
        XCTAssertEqual(s.title, "Midnight Signal")
        XCTAssertEqual(s.artist, "Dummy Artist")
        XCTAssertEqual(s.album, "Test Pattern")
        XCTAssertEqual(s.duration, 200.04, accuracy: 1e-9)
        XCTAssertEqual(s.position, 42.5, accuracy: 1e-9)
        XCTAssertTrue(s.isPlaying)
        XCTAssertFalse(s.isAd)
        XCTAssertTrue(s.isReady)
    }

    func testMetadataEmptyUsesByline() throws {
        let s = try parsed("metadata_empty")
        XCTAssertEqual(s.title, "Neon Rain")
        XCTAssertEqual(s.artist, "Dummy Artist")
        XCTAssertEqual(s.album, "Night Drive")
    }

    func testVideoBylineGivesNoAlbum() throws {
        let s = try parsed("metadata_empty_video")
        XCTAssertEqual(s.artist, "Dummy Artist")
        XCTAssertEqual(s.album, "")
    }

    func testDurationZeroIsNotReady() throws {
        let s = try parsed("dur_zero")
        XCTAssertFalse(s.isReady)
        XCTAssertNil(s.song.duration)
    }

    func testEmptyTitleIsNotReady() {
        let s = PlayerSnapshot(title: "", artist: "a", duration: 100, position: 0, isPlaying: true)
        XCTAssertFalse(s.isReady)
    }

    func testAd() throws {
        XCTAssertTrue(try parsed("ad").isAd)
    }

    func testPageError() throws {
        let result = PlayerSnapshot.parse(json: try jsFixture("err"))
        XCTAssertEqual(result, .pageError("TypeError: Cannot read properties of null (reading 'querySelector')"))
    }

    func testOversizeInputRejected() {
        let big = #"{"v":1,"title":""# + String(repeating: "x", count: 9000) + #"","dur":1}"#
        XCTAssertEqual(PlayerSnapshot.parse(json: big), .invalid)
    }

    func testJustUnderLimitAccepted() {
        let title = String(repeating: "x", count: 8000)
        guard case .snapshot(let s) = PlayerSnapshot.parse(json: #"{"v":1,"title":"\#(title)","dur":1}"#) else {
            return XCTFail("expected a snapshot")
        }
        XCTAssertEqual(s.title.count, 300) // trimmed to 300 characters
    }

    func testControlCharactersStripped() throws {
        let s = try parsed("control_chars")
        XCTAssertEqual(s.title, "Midnight Signal")
        XCTAssertEqual(s.artist, "Dummy [31m Artist")
        XCTAssertFalse(s.title.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) })
    }

    func testNotJSONOrWrongVersionIsInvalid() throws {
        XCTAssertEqual(PlayerSnapshot.parse(json: "missing value"), .invalid)
        XCTAssertEqual(PlayerSnapshot.parse(json: ""), .invalid)
        XCTAssertEqual(PlayerSnapshot.parse(json: try jsFixture("wrong_version")), .invalid)
    }

    func testNegativeNumbersBecomeZero() throws {
        let s = try parsed("not_finite")
        XCTAssertEqual(s.duration, 0)
        XCTAssertEqual(s.position, 0)
    }

    func testPlayerBarSongTimeWinsOverStreamTime() throws {
        let s = try parsed("stream_time")
        XCTAssertEqual(s.duration, 252)
        XCTAssertEqual(s.position, 153)
        XCTAssertEqual(s.streamTime ?? 0, 772.136886, accuracy: 1e-9)
        XCTAssertEqual(s.song.duration, 252)
    }

    func testNoProgressBarFallsBackToVideo() throws {
        let s = try parsed("no_progress_bar")
        XCTAssertEqual(s.duration, 200.5, accuracy: 1e-9)
        XCTAssertEqual(s.position, 42.25, accuracy: 1e-9)
        XCTAssertNil(s.streamTime)
    }

    func testOldSnippetShapeStillParses() throws {
        let s = try parsed("normal") // no spos/sdur fields
        XCTAssertNil(s.streamTime)
        XCTAssertEqual(s.position, 42.5, accuracy: 1e-9)
    }

    func testSnippetMatchesAppCopyByteForByte() throws {
        let fixture = try Data(contentsOf: fixtureURL("snippet.js"))
        let app = try Data(contentsOf: fixtureURL("../../../Sources/LyricsKu/Chrome/snippet.js"))
        XCTAssertFalse(fixture.isEmpty)
        XCTAssertEqual(fixture, app)
    }

    func testSnippetReturnsTheFieldsTheParserReads() throws {
        let snippet = try String(contentsOf: fixtureURL("snippet.js"), encoding: .utf8)
        for field in ["v: 1", "title:", "artist:", "album:", "byline:", "dur:", "pos:", "spos:", "sdur:", "playing:", "ad:", "err:"] {
            XCTAssertTrue(snippet.contains(field), field)
        }
    }
}
