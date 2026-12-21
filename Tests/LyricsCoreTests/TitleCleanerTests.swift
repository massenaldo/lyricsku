import XCTest
@testable import LyricsCore

final class TitleCleanerTests: XCTestCase {
    let titleTable: [(String, String)] = [
        ("Midnight Signal (Official Video)", "Midnight Signal"),
        ("Midnight Signal (Official Music Video)", "Midnight Signal"),
        ("Midnight Signal [Official Audio]", "Midnight Signal"),
        ("Midnight Signal (Lyric Video)", "Midnight Signal"),
        ("Midnight Signal (Lyrics)", "Midnight Signal"),
        ("Midnight Signal (Audio)", "Midnight Signal"),
        ("Midnight Signal (Visualizer)", "Midnight Signal"),
        ("Midnight Signal (MV)", "Midnight Signal"),
        ("Midnight Signal (official video)", "Midnight Signal"),
        ("Midnight Signal | Dummy Records", "Midnight Signal"),
        ("Midnight Signal (feat. Someone Else)", "Midnight Signal"),
        ("Midnight Signal [ft. Someone Else]", "Midnight Signal"),
        ("Midnight Signal feat. Someone Else", "Midnight Signal"),
        ("Midnight Signal ft. Someone Else (Official Video)", "Midnight Signal"),
        ("Midnight Signal (Official Video) [HD]", "Midnight Signal"),
        ("Midnight Signal - Official Video", "Midnight Signal - Official Video"),
        ("Midnight Signal (Live at Nowhere)", "Midnight Signal (Live at Nowhere)"),
        ("Neon Rain", "Neon Rain"),
        ("Aftershift", "Aftershift"),
    ]

    func testTitleTable() {
        for (input, expected) in titleTable {
            XCTAssertEqual(TitleCleaner.cleanTitle(input), expected, input)
        }
    }

    func testNeverEmptiesATitle() {
        for input in ["(Official Video)", "| channel", "feat. Someone", "[Audio]", "  "] {
            XCTAssertFalse(TitleCleaner.cleanTitle(input).isEmpty && !input.trimmingCharacters(in: .whitespaces).isEmpty, input)
        }
        XCTAssertEqual(TitleCleaner.cleanTitle("(Official Video)"), "(Official Video)")
    }

    func testWordsInsideTitleAreKept() {
        XCTAssertEqual(TitleCleaner.cleanTitle("Audio Visual Love"), "Audio Visual Love")
        XCTAssertEqual(TitleCleaner.cleanTitle("Draft Lyrics"), "Draft Lyrics")
        XCTAssertEqual(TitleCleaner.cleanTitle("Left Feather"), "Left Feather")
    }

    func testArtistTopicSuffixDropped() {
        XCTAssertEqual(TitleCleaner.cleanArtist("Dummy Artist - Topic"), "Dummy Artist")
        XCTAssertEqual(TitleCleaner.cleanArtist("Dummy Artist - topic"), "Dummy Artist")
        XCTAssertEqual(TitleCleaner.cleanArtist("Dummy Artist"), "Dummy Artist")
        XCTAssertEqual(TitleCleaner.cleanArtist(" - Topic"), "- Topic")
    }
}
