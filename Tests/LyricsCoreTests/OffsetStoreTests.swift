import XCTest
@testable import LyricsCore

final class OffsetStoreTests: XCTestCase {
    var dir: URL!
    var file: URL { dir.appendingPathComponent("nested/offsets.json") }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("OffsetStoreTests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testUnknownSongIsZero() {
        XCTAssertEqual(OffsetStore(fileURL: file).offset(for: "dummy artist|midnight signal"), 0)
    }

    func testAdjustInHalfSecondSteps() throws {
        let store = OffsetStore(fileURL: file)
        XCTAssertEqual(try store.adjust(by: 1, for: "a"), 0.5)
        XCTAssertEqual(try store.adjust(by: 1, for: "a"), 1.0)
        XCTAssertEqual(try store.adjust(by: -3, for: "a"), -0.5)
    }

    func testSetRoundsToStep() throws {
        let store = OffsetStore(fileURL: file)
        XCTAssertEqual(try store.set(0.74, for: "a"), 0.5)
        XCTAssertEqual(try store.set(0.76, for: "a"), 1.0)
        XCTAssertEqual(try store.set(-1.3, for: "a"), -1.5)
    }

    func testClampsToTenSeconds() throws {
        let store = OffsetStore(fileURL: file)
        XCTAssertEqual(try store.set(25, for: "a"), 10)
        XCTAssertEqual(try store.adjust(by: 1, for: "a"), 10)
        XCTAssertEqual(try store.set(-12, for: "a"), -10)
    }

    func testKeyedPerSong() throws {
        let store = OffsetStore(fileURL: file)
        try store.set(1.5, for: "song one")
        XCTAssertEqual(store.offset(for: "song one"), 1.5)
        XCTAssertEqual(store.offset(for: "song two"), 0)
    }

    func testPersistsAcrossInstances() throws {
        try OffsetStore(fileURL: file).set(-2, for: "song one")
        XCTAssertEqual(OffsetStore(fileURL: file).offset(for: "song one"), -2)
    }

    func testFileIsPlainJSONDictionary() throws {
        try OffsetStore(fileURL: file).set(0.5, for: "song one")
        let data = try Data(contentsOf: file)
        let decoded = try JSONDecoder().decode([String: Double].self, from: data)
        XCTAssertEqual(decoded, ["song one": 0.5])
    }

    func testZeroRemovesTheEntry() throws {
        let store = OffsetStore(fileURL: file)
        try store.set(1, for: "song one")
        try store.set(0, for: "song one")
        let decoded = try JSONDecoder().decode([String: Double].self, from: Data(contentsOf: file))
        XCTAssertEqual(decoded, [:])
    }

    func testCorruptFileStartsEmpty() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file)
        XCTAssertEqual(OffsetStore(fileURL: file).offset(for: "a"), 0)
    }

    func testLoadedValuesAreNormalised() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"a": 99, "b": 0.3}"#.utf8).write(to: file)
        let store = OffsetStore(fileURL: file)
        XCTAssertEqual(store.offset(for: "a"), 10)
        XCTAssertEqual(store.offset(for: "b"), 0.5)
    }

    func testNonFiniteBecomesZero() {
        XCTAssertEqual(OffsetStore.normalised(.nan), 0)
        XCTAssertEqual(OffsetStore.normalised(-0.1), 0)
        XCTAssertEqual(OffsetStore.normalised(-0.1).sign, .plus)
    }
}
