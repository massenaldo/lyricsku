import XCTest
@testable import LyricsCore

final class ChromeErrorClassifierTests: XCTestCase {
    func testJavaScriptOffAppleEventsWording() {
        let msg = "Google Chrome got an error: Executing JavaScript through AppleScript is turned off. "
            + "To turn it on, from the menu bar, go to View > Developer > Allow JavaScript from Apple Events."
        XCTAssertEqual(ChromeErrorClassifier.classify(number: 12, message: msg), .javascriptOff)
    }

    func testJavaScriptOffTurnedOffWording() {
        let msg = "Executing JavaScript through AppleScript is turned off. For more information: https://support.google.com/chrome/?p=applescript"
        XCTAssertEqual(ChromeErrorClassifier.classify(number: nil, message: msg), .javascriptOff)
    }

    func testJavaScriptOffIsCaseInsensitive() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -2700, message: "ALLOW JAVASCRIPT FROM APPLE EVENTS"), .javascriptOff)
    }

    func testNotPermitted() {
        let msg = "Not authorized to send Apple events to Google Chrome."
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -1743, message: msg), .automationDenied)
    }

    func testWouldRequireConsent() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -1744, message: "consent"), .automationDenied)
    }

    func testTimeoutIsTransient() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -1712, message: "AppleEvent timed out."), .transientError)
    }

    func testProcessNotFoundIsTransient() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -600, message: "Application isn't running."), .transientError)
    }

    func testConnectionInvalidIsTransient() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -609, message: "Connection is invalid."), .transientError)
    }

    func testUnknownErrorIsTransient() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: -1728, message: "Can't get tab id 5 of window id 1."), .transientError)
        XCTAssertEqual(ChromeErrorClassifier.classify(number: nil, message: ""), .transientError)
    }

    func testJavaScriptWithoutAppleEventsIsNotJavaScriptOff() {
        XCTAssertEqual(ChromeErrorClassifier.classify(number: nil, message: "JavaScript error on the page"), .transientError)
    }

    func testPermissionStatuses() {
        XCTAssertEqual(ChromeErrorClassifier.permission(fromStatus: 0), .allowed)
        XCTAssertEqual(ChromeErrorClassifier.permission(fromStatus: -1744), .notDetermined)
        XCTAssertEqual(ChromeErrorClassifier.permission(fromStatus: -1743), .denied)
        XCTAssertEqual(ChromeErrorClassifier.permission(fromStatus: -600), .targetNotRunning)
        XCTAssertEqual(ChromeErrorClassifier.permission(fromStatus: -50), .unknown(-50))
    }

    // MARK: Transient hold and menu lines

    func testTransientKeepsLastStateForThreeSeconds() {
        var hold = TransientHold()
        let playing = ReaderStatus.ok(PlayerSnapshot(title: "t", artist: "a", duration: 100, position: 1, isPlaying: true))
        XCTAssertEqual(hold.filter(playing, now: 10), playing)
        XCTAssertEqual(hold.filter(.transientError, now: 11), playing)
        XCTAssertEqual(hold.filter(.transientError, now: 13), playing)
        XCTAssertEqual(hold.filter(.transientError, now: 13.5), .noMusicTab)
    }

    func testTransientWithNoHistoryIsNoMusicTab() {
        var hold = TransientHold()
        XCTAssertEqual(hold.filter(.transientError, now: 0), .noMusicTab)
    }

    func testMenuLinesUseSpecCopy() {
        XCTAssertEqual(ReaderStatus.chromeNotRunning.menuLine, "Chrome is not running")
        XCTAssertEqual(ReaderStatus.noMusicTab.menuLine, "Open music.youtube.com in Chrome")
        XCTAssertEqual(ReaderStatus.javascriptOff.menuLine, "Turn on JavaScript from Apple Events in Chrome")
        XCTAssertEqual(ReaderStatus.automationDenied.menuLine, "Allow Automation for Chrome")
        let paused = PlayerSnapshot(title: "t", artist: "a", duration: 100, position: 1, isPlaying: false)
        XCTAssertEqual(ReaderStatus.ok(paused).menuLine, "Chrome connected · paused")
    }
}
