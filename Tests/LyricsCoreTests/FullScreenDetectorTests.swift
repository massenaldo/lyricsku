import Foundation
import LyricsCore
import XCTest

final class FullScreenDetectorTests: XCTestCase {
    /// Main display 1512x982, and a second 1920x1080 display to its right (CoreGraphics space).
    let main = ScreenRect(x: 0, y: 0, width: 1512, height: 982)
    let second = ScreenRect(x: 1512, y: 0, width: 1920, height: 1080)

    struct Fixture {
        var frontmostPID: Int32?
        var windows: [WindowInfo]
    }

    func fixture(_ name: String) throws -> Fixture {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/windows/\(name).json")
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
        let list = object["windows"] as? [[String: Any]] ?? []
        let pid = (object["frontmostPID"] as? NSNumber).map { Int32(truncating: $0) }
        return Fixture(frontmostPID: pid, windows: FullScreenDetector.windows(fromWindowList: list))
    }

    func detect(_ f: Fixture, on screen: ScreenRect) -> Bool {
        FullScreenDetector.isFullScreen(windows: f.windows, frontmostPID: f.frontmostPID, screenFrame: screen)
    }

    func testChromeFullScreenVideoIsFullScreen() throws {
        XCTAssertTrue(detect(try fixture("chrome_fullscreen_video"), on: main))
    }

    func testMaximisedWindowIsNotFullScreen() throws {
        XCTAssertFalse(detect(try fixture("chrome_maximised"), on: main))
    }

    func testFullScreenOnOtherDisplayDoesNotCountForThePillsDisplay() throws {
        XCTAssertFalse(detect(try fixture("fullscreen_second_display"), on: main))
    }

    func testFullScreenOnThePillsSecondDisplayCounts() throws {
        XCTAssertTrue(detect(try fixture("fullscreen_second_display"), on: second))
    }

    func testFrontmostAppWithNoWindowsIsNotFullScreen() throws {
        XCTAssertFalse(detect(try fixture("frontmost_no_windows"), on: main))
    }

    func testNonZeroLayerIsNotFullScreen() throws {
        XCTAssertFalse(detect(try fixture("overlay_layer_covers_screen"), on: main))
    }

    func testEntriesWithoutBoundsAreSkipped() throws {
        XCTAssertEqual(try fixture("overlay_layer_covers_screen").windows.count, 1)
    }

    func testNoFrontmostAppIsNotFullScreen() throws {
        var f = try fixture("chrome_fullscreen_video")
        f.frontmostPID = nil
        XCTAssertFalse(detect(f, on: main))
    }

    func testAnotherAppsFullScreenWindowDoesNotCount() throws {
        var f = try fixture("chrome_fullscreen_video")
        f.frontmostPID = 410
        XCTAssertFalse(detect(f, on: main))
    }

    func testBoundsWithinOnePointStillMatch() {
        let w = WindowInfo(ownerPID: 1, layer: 0, bounds: ScreenRect(x: 0.5, y: 0, width: 1511.5, height: 982.4))
        XCTAssertTrue(FullScreenDetector.isFullScreen(windows: [w], frontmostPID: 1, screenFrame: main))
    }

    func testEmptyScreenFrameIsNeverFullScreen() {
        let w = WindowInfo(ownerPID: 1, layer: 0, bounds: ScreenRect(x: 0, y: 0, width: 0, height: 0))
        XCTAssertFalse(FullScreenDetector.isFullScreen(windows: [w], frontmostPID: 1,
                                                       screenFrame: ScreenRect(x: 0, y: 0, width: 0, height: 0)))
    }

    func testCocoaToCoreGraphicsFrame() {
        // A 1920x1080 display placed above a 982 pt high main display: Cocoa y 982, CoreGraphics y -1080.
        let cocoa = ScreenRect(x: 0, y: 982, width: 1920, height: 1080)
        XCTAssertEqual(FullScreenDetector.coreGraphicsFrame(of: cocoa, mainScreenHeight: 982),
                       ScreenRect(x: 0, y: -1080, width: 1920, height: 1080))
        XCTAssertEqual(FullScreenDetector.coreGraphicsFrame(of: main, mainScreenHeight: 982), main)
    }
}
