import LyricsCore
import XCTest

final class OverlayPlacementTests: XCTestCase {
    // Cocoa space: a 1512x982 screen with a 33 pt menu bar and a 70 pt Dock.
    let screen = ScreenRect(x: 0, y: 0, width: 1512, height: 982)
    let visible = ScreenRect(x: 0, y: 70, width: 1512, height: 879)
    let pill = ScreenSize(width: 600, height: 94)

    func testDefaultAnchorIsCentred132AboveTheDock() {
        XCTAssertEqual(OverlayPlacement.defaultAnchor(visibleFrame: visible), ScreenPoint(x: 756, y: 202))
    }

    func testClampKeepsThePillOnScreen() {
        let a = OverlayPlacement.clamp(anchor: ScreenPoint(x: 10, y: -50), pillSize: pill, in: screen)
        XCTAssertEqual(a, ScreenPoint(x: 300, y: 0))
        let b = OverlayPlacement.clamp(anchor: ScreenPoint(x: 1500, y: 980), pillSize: pill, extraTop: 44, in: screen)
        XCTAssertEqual(b, ScreenPoint(x: 1212, y: 982 - 94 - 44))
    }

    func testClampLeavesAnInsideAnchorAlone() {
        let a = ScreenPoint(x: 700, y: 400)
        XCTAssertEqual(OverlayPlacement.clamp(anchor: a, pillSize: pill, in: screen), a)
    }

    func testLiftRaisesALowPillTo25Percent() {
        let a = OverlayPlacement.lifted(anchor: ScreenPoint(x: 400, y: 202), screenFrame: screen)
        XCTAssertEqual(a, ScreenPoint(x: 400, y: 245.5))
    }

    func testLiftLeavesAHighPillAlone() {
        let a = ScreenPoint(x: 400, y: 500)
        XCTAssertEqual(OverlayPlacement.lifted(anchor: a, screenFrame: screen), a)
    }

    func testLiftUsesTheScreensOwnOrigin() {
        let upper = ScreenRect(x: 0, y: 982, width: 1920, height: 1080)
        XCTAssertEqual(OverlayPlacement.lifted(anchor: ScreenPoint(x: 900, y: 1000), screenFrame: upper),
                       ScreenPoint(x: 900, y: 982 + 270))
    }

    func testSavedAnchorIsUsedOnItsDisplayOnly() {
        let p = OverlayPosition(saved: SavedAnchor(displayUUID: "A", anchorX: 500, anchorY: 600))
        XCTAssertEqual(p.restingAnchor(displayUUID: "A", screenFrame: screen, visibleFrame: visible, pillSize: pill),
                       ScreenPoint(x: 500, y: 600))
        XCTAssertEqual(p.restingAnchor(displayUUID: "B", screenFrame: screen, visibleFrame: visible, pillSize: pill),
                       ScreenPoint(x: 756, y: 202))
    }

    func testSavedAnchorIsClampedOnLaunch() {
        let p = OverlayPosition(saved: SavedAnchor(displayUUID: "A", anchorX: 5000, anchorY: 600))
        XCTAssertEqual(p.restingAnchor(displayUUID: "A", screenFrame: screen, visibleFrame: visible, pillSize: pill).x, 1212)
    }

    /// TASKS T6: the lift is never written to the saved position.
    func testLiftIsNeverSaved() {
        let saved = SavedAnchor(displayUUID: "A", anchorX: 500, anchorY: 150)
        var p = OverlayPosition(saved: saved)
        let resting = p.restingAnchor(displayUUID: "A", screenFrame: screen, visibleFrame: visible, pillSize: pill)
        let shown = p.shownAnchor(resting: resting, fullScreen: true, screenFrame: screen)
        XCTAssertEqual(shown, ScreenPoint(x: 500, y: 245.5))
        XCTAssertTrue(p.isLifted)
        XCTAssertEqual(p.saved, saved)
        // Leaving full screen goes back to the saved spot.
        XCTAssertEqual(p.shownAnchor(resting: resting, fullScreen: false, screenFrame: screen), ScreenPoint(x: 500, y: 150))
        XCTAssertFalse(p.isLifted)
        XCTAssertEqual(p.saved, saved)
    }

    func testDragWhileLiftedSavesTheDroppedSpot() {
        var p = OverlayPosition()
        _ = p.shownAnchor(resting: ScreenPoint(x: 756, y: 202), fullScreen: true, screenFrame: screen)
        let s = p.dragEnded(at: ScreenPoint(x: 300, y: 700), displayUUID: "A")
        XCTAssertEqual(s, SavedAnchor(displayUUID: "A", anchorX: 300, anchorY: 700))
        XCTAssertEqual(p.saved, s)
        XCTAssertFalse(p.isLifted)
    }

    func testResetToDefaultForgetsTheSavedSpot() {
        var p = OverlayPosition(saved: SavedAnchor(displayUUID: "A", anchorX: 1, anchorY: 2))
        p.resetToDefault()
        XCTAssertNil(p.saved)
    }

    func testSavedAnchorRoundTripsThroughJSON() throws {
        let s = SavedAnchor(displayUUID: "37D8832A-2D66-02CA-B9F7-8F30A301B230", anchorX: 640.5, anchorY: 210)
        let data = try JSONEncoder().encode(s)
        XCTAssertEqual(try JSONDecoder().decode(SavedAnchor.self, from: data), s)
    }
}
