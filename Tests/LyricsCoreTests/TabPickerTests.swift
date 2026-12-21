import XCTest
@testable import LyricsCore

final class TabPickerTests: XCTestCase {
    let a = TabRef(windowID: 1, tabID: 10)
    let b = TabRef(windowID: 1, tabID: 11)
    let c = TabRef(windowID: 2, tabID: 20)

    func testNoTabs() {
        var p = TabPicker()
        XCTAssertNil(p.update(tabs: [], playing: [:], now: 0))
    }

    func testOneTabIsUsedEvenIfPaused() {
        var p = TabPicker()
        XCTAssertEqual(p.update(tabs: [a], playing: [a: false], now: 0), a)
        XCTAssertEqual(p.update(tabs: [a], playing: [:], now: 3), a)
    }

    func testTwoTabsOnePlaying() {
        var p = TabPicker()
        XCTAssertEqual(p.update(tabs: [a, b], playing: [a: false, b: true], now: 0), b)
    }

    func testTwoPlayingMostRecentWins() {
        var p = TabPicker()
        p.update(tabs: [a, b], playing: [a: true, b: false], now: 0)
        XCTAssertEqual(p.target, a)
        // b starts playing later while a keeps playing: b is the most recent.
        XCTAssertEqual(p.update(tabs: [a, b], playing: [a: true, b: true], now: 3), b)
        XCTAssertEqual(p.update(tabs: [a, b], playing: [a: true, b: true], now: 6), b)
    }

    func testMostRecentAfterRestart() {
        var p = TabPicker()
        p.update(tabs: [a, b], playing: [a: true, b: true], now: 0)
        p.update(tabs: [a, b], playing: [a: false, b: true], now: 3)
        // a starts again: now a is the most recent.
        XCTAssertEqual(p.update(tabs: [a, b], playing: [a: true, b: true], now: 6), a)
    }

    func testNonePlayingKeepsLastTarget() {
        var p = TabPicker()
        p.update(tabs: [a, b, c], playing: [c: true], now: 0)
        XCTAssertEqual(p.update(tabs: [a, b, c], playing: [a: false, b: false, c: false], now: 3), c)
    }

    func testNonePlayingWithNoHistoryUsesFirst() {
        var p = TabPicker()
        XCTAssertEqual(p.update(tabs: [b, a], playing: [a: false, b: false], now: 0), b)
    }

    func testTargetTabVanishes() {
        var p = TabPicker()
        p.update(tabs: [a, b], playing: [b: true], now: 0)
        XCTAssertEqual(p.target, b)
        XCTAssertEqual(p.update(tabs: [a, c], playing: [a: false, c: false], now: 3), a)
    }

    func testTargetVanishedClearsUntilNextScan() {
        var p = TabPicker()
        p.update(tabs: [a], playing: [:], now: 0)
        p.targetVanished()
        XCTAssertNil(p.target)
        XCTAssertEqual(p.update(tabs: [a], playing: [:], now: 1), a)
    }

    func testAllTabsClosed() {
        var p = TabPicker()
        p.update(tabs: [a, b], playing: [a: true], now: 0)
        XCTAssertNil(p.update(tabs: [], playing: [:], now: 3))
    }
}
