import XCTest
@testable import LyricsCore

/// Reads a fixture next to this file, so Package.swift needs no resources entry.
func lrcFixture(_ name: String, file: StaticString = #filePath) throws -> String {
    let url = URL(fileURLWithPath: "\(file)")
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/lrc/\(name).lrc")
    return try String(contentsOf: url, encoding: .utf8)
}

final class LRCParserTests: XCTestCase {
    func testBasicTwoDigitFractions() throws {
        let parsed = LRCParser.parse(try lrcFixture("basic"))
        XCTAssertEqual(parsed.lines.count, 4)
        XCTAssertEqual(parsed.lines[0], LyricLine(time: 12.5, text: "Static on the radio tonight"))
        XCTAssertEqual(parsed.lines[2].time, 20.75, accuracy: 1e-9)
        XCTAssertEqual(parsed.lines[3].text, "Midnight signal, call again")
    }

    func testMetadataTagsAreReadAndNotLines() throws {
        let parsed = LRCParser.parse(try lrcFixture("basic"))
        XCTAssertEqual(parsed.metadata["ar"], "Dummy Artist")
        XCTAssertEqual(parsed.metadata["ti"], "Midnight Signal")
        XCTAssertEqual(parsed.metadata["al"], "Test Pattern")
        XCTAssertEqual(parsed.metadata["length"], "03:20")
        XCTAssertEqual(parsed.metadata["by"], "LyricsKu fixtures")
        XCTAssertFalse(parsed.lines.contains { $0.text.contains("Dummy Artist") })
    }

    func testThreeDigitOneDigitAndNoFraction() throws {
        let times = LRCParser.parse(try lrcFixture("precision")).lines.map(\.time)
        XCTAssertEqual(times.count, 4)
        XCTAssertEqual(times[0], 1.5, accuracy: 1e-9)
        XCTAssertEqual(times[1], 2.25, accuracy: 1e-9)
        XCTAssertEqual(times[2], 3.0, accuracy: 1e-9)
        XCTAssertEqual(times[3], 64.07, accuracy: 1e-9)
    }

    func testSeveralStampsOnOneLine() throws {
        let lines = LRCParser.parse(try lrcFixture("multistamp_unsorted")).lines
        let repeated = lines.filter { $0.text == "Hold the line, hold the line" }.map(\.time)
        XCTAssertEqual(repeated, [10, 40])
    }

    func testUnsortedInputIsSortedStably() throws {
        let lines = LRCParser.parse(try lrcFixture("multistamp_unsorted")).lines
        XCTAssertEqual(lines.map(\.time), [10, 20, 20, 30, 40])
        XCTAssertEqual(lines[1].text, "Second verse on a borrowed train")
        XCTAssertEqual(lines[2].text, "Same time, written second")
    }

    func testPositiveOffsetMakesLinesSooner() throws {
        let parsed = LRCParser.parse(try lrcFixture("offset"))
        XCTAssertEqual(parsed.metadata["offset"], "+250")
        XCTAssertEqual(parsed.lines.map(\.time)[0], 9.75, accuracy: 1e-9)
        XCTAssertEqual(parsed.lines.map(\.time)[1], 11.75, accuracy: 1e-9)
    }

    func testNegativeOffsetMakesLinesLater() throws {
        let lines = LRCParser.parse(try lrcFixture("negative_offset")).lines
        XCTAssertEqual(lines.first?.time ?? 0, 10.5, accuracy: 1e-9)
    }

    func testOffsetNeverGoesBelowZero() {
        let lines = LRCParser.parse("[offset:+5000]\n[00:01.00]Early").lines
        XCTAssertEqual(lines.first?.time, 0)
    }

    func testBOMAndCRLF() throws {
        let parsed = LRCParser.parse(try lrcFixture("bom_crlf"))
        XCTAssertEqual(parsed.metadata["ti"], "Windows File")
        XCTAssertEqual(parsed.lines.map(\.text), ["Carriage returns everywhere", "Still one line each"])
        XCTAssertFalse(parsed.lines.contains { $0.text.contains("\r") })
    }

    func testEnhancedWordTagsRemoved() throws {
        let lines = LRCParser.parse(try lrcFixture("enhanced")).lines
        XCTAssertEqual(lines.map(\.text), ["Neon rain on the glass", "Slow motion"])
    }

    func testEmptyTextIsInstrumentalBreak() throws {
        let lines = LRCParser.parse(try lrcFixture("breaks_garbage")).lines
        let gap = try XCTUnwrap(lines.first { $0.time == 9 })
        XCTAssertTrue(gap.isBreak)
    }

    func testGarbageLinesSkipped() throws {
        let lines = LRCParser.parse(try lrcFixture("breaks_garbage")).lines
        XCTAssertEqual(lines.map(\.text), ["First line", "", "After the break", "Last line"])
        XCTAssertEqual(lines.map(\.time), [5, 9, 15, 20])
    }

    func testEmptyInput() {
        XCTAssertEqual(LRCParser.parse("").lines, [])
        XCTAssertEqual(LRCParser.parse("\u{FEFF}").lines, [])
    }

    func testAngleBracketThatIsNotATagIsKept() {
        let lines = LRCParser.parse("[00:01.00]a <3 b").lines
        XCTAssertEqual(lines.first?.text, "a <3 b")
    }
}
