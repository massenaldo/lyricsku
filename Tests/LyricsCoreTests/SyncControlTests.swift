import XCTest
@testable import LyricsCore

final class SyncControlTests: XCTestCase {
    // MARK: Text

    func testValueTextSignsAndZero() {
        XCTAssertEqual(SyncControl.valueText(0.5), "+0.5 s")
        XCTAssertEqual(SyncControl.valueText(-1.0), "−1.0 s")
        XCTAssertEqual(SyncControl.valueText(0), "0.0 s")
        XCTAssertEqual(SyncControl.valueText(-0.0), "0.0 s")
        XCTAssertEqual(SyncControl.valueText(10), "+10.0 s")
        XCTAssertEqual(SyncControl.valueText(-10), "−10.0 s")
    }

    func testValueCellShowsResetOnlyWhenPointedAtAndNotZero() {
        XCTAssertEqual(SyncControl.valueCellText(0.5, pointed: true), "Reset")
        XCTAssertEqual(SyncControl.valueCellText(0.5, pointed: false), "+0.5 s")
        XCTAssertEqual(SyncControl.valueCellText(0, pointed: true), "0.0 s")
    }

    func testSpokenValue() {
        XCTAssertEqual(SyncControl.spokenValue(0.5), "plus 0.5 seconds")
        XCTAssertEqual(SyncControl.spokenValue(-1.5), "minus 1.5 seconds")
        XCTAssertEqual(SyncControl.spokenValue(0), "0 seconds")
    }

    func testValueAccessibilityLabel() {
        XCTAssertEqual(SyncControl.valueAccessibilityLabel(0.5),
                       "Sync offset plus 0.5 seconds, saved for this song. Reset to 0")
        XCTAssertEqual(SyncControl.valueAccessibilityLabel(0), "Sync offset 0 seconds")
    }

    func testAnnouncement() {
        XCTAssertEqual(SyncControl.announcement(0.5), "Saved, plus 0.5 seconds")
        XCTAssertEqual(SyncControl.announcement(0), "Saved, 0 seconds")
    }

    // MARK: Limits

    func testButtonsDisableAtTheLimits() {
        XCTAssertFalse(SyncControl.canDecrease(-OffsetStore.limit))
        XCTAssertTrue(SyncControl.canDecrease(-OffsetStore.limit + OffsetStore.step))
        XCTAssertFalse(SyncControl.canIncrease(OffsetStore.limit))
        XCTAssertTrue(SyncControl.canIncrease(OffsetStore.limit - OffsetStore.step))
        XCTAssertTrue(SyncControl.canDecrease(0))
        XCTAssertTrue(SyncControl.canIncrease(0))
    }

    // MARK: Availability

    func testEnabledOnlyForSyncedLyricsWithASong() {
        XCTAssertEqual(SyncControl.availability(state: .lyrics, hasSong: true), .enabled)
    }

    func testNotTimedExplainsItself() {
        let a = SyncControl.availability(state: .notTimed, hasSong: true)
        XCTAssertEqual(a, .needsTimedLyrics)
        XCTAssertEqual(a.helpText, "Sync needs timed lyrics")
    }

    func testOtherStatesAskForASong() {
        let states: [OverlayState] = [
            .hidden, .nothingPlaying, .finding(title: "x"), .serviceUnreachable,
            .noLyrics(title: "x", artist: "y", instrumental: false), .waitingForChrome(.javascriptOff),
        ]
        for state in states {
            let a = SyncControl.availability(state: state, hasSong: true)
            XCTAssertEqual(a, .needsSong, "\(state)")
            XCTAssertEqual(a.helpText, "Play a song with timed lyrics to adjust sync")
        }
    }

    func testNoSongDisablesEvenWithLyricsState() {
        XCTAssertEqual(SyncControl.availability(state: .lyrics, hasSong: false), .needsSong)
        XCTAssertEqual(SyncControl.availability(state: .notTimed, hasSong: false), .needsSong)
    }

    func testOnlyEnabledHasNoHelpText() {
        XCTAssertNil(SyncControl.Availability.enabled.helpText)
        XCTAssertTrue(SyncControl.Availability.enabled.isEnabled)
        XCTAssertFalse(SyncControl.Availability.needsSong.isEnabled)
    }

    // MARK: Saved feedback

    func testNothingShownBeforeAPress() {
        let f = SyncControl.Feedback()
        XCTAssertFalse(f.isSaved(at: 100))
        XCTAssertFalse(f.isHighlighted(at: 100))
    }

    func testSavedLastsOneAndAHalfSecondsAndHighlightSixTenths() {
        var f = SyncControl.Feedback()
        f.press(at: 10)
        XCTAssertTrue(f.isSaved(at: 10))
        XCTAssertTrue(f.isSaved(at: 11.49))
        XCTAssertFalse(f.isSaved(at: 11.5))
        XCTAssertTrue(f.isHighlighted(at: 10.59))
        XCTAssertFalse(f.isHighlighted(at: 10.61))
    }

    func testAnotherPressRestartsTheTimers() {
        var f = SyncControl.Feedback()
        f.press(at: 10)
        f.press(at: 11)
        XCTAssertTrue(f.isSaved(at: 12.4))
        XCTAssertFalse(f.isSaved(at: 12.5))
        XCTAssertTrue(f.isHighlighted(at: 11.5))
    }

    func testDelaysForTheAppTimers() {
        XCTAssertEqual(SyncControl.Feedback.savedDuration, 1.5)
        XCTAssertEqual(SyncControl.Feedback.highlightDuration, 0.6)
    }

    func testLabelReadsSavedWhileSaved() {
        XCTAssertEqual(SyncControl.label(saved: true), "Saved")
        XCTAssertEqual(SyncControl.label(saved: false), "Sync")
    }
}
