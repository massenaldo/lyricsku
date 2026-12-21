import Foundation
import LyricsCore
import XCTest

final class OverlayStateMachineTests: XCTestCase {
    var m = OverlayStateMachine()

    override func setUpWithError() throws {
        m = OverlayStateMachine()
    }

    func snap(_ title: String = "Midnight Signal", playing: Bool = true) -> ReaderStatus {
        .ok(PlayerSnapshot(title: title, artist: "Dummy Artist", album: "Test Pattern", duration: 214,
                           position: 12, isPlaying: playing))
    }

    /// Feeds the playing song at `now` and returns the commands.
    @discardableResult
    func play(_ title: String = "Midnight Signal", at now: Double, playing: Bool = true) -> [OverlayStateMachine.Command] {
        m.reader(snap(title, playing: playing), readyForLookup: true, at: now)
    }

    var key: SongKey { m.currentSong!.key }

    /// Plays from 0, settles, starts the lookup at 0.6 and finishes it at `doneAt`.
    func lookedUp(_ outcome: LookupOutcome, doneAt: Double = 1.0) {
        play(at: 0)
        XCTAssertEqual(m.tick(at: 0.6).count, 1)
        m.lookupFinished(key: key, outcome: outcome, at: doneAt)
    }

    // MARK: Lookup start and finding

    func testNoLookupBeforeTheKeySettles() {
        XCTAssertEqual(play(at: 0), [])
        XCTAssertEqual(m.tick(at: 0.5), [])
    }

    func testLookupStartsOnceSettled() {
        play(at: 0)
        XCTAssertEqual(m.tick(at: 0.6), [.lookup(m.currentSong!)])
        XCTAssertEqual(m.tick(at: 0.7), [], "only one lookup at a time")
    }

    func testNoLookupWhileTheClockIsNotReady() {
        XCTAssertEqual(m.reader(snap(), readyForLookup: false, at: 0), [])
        XCTAssertEqual(m.reader(snap(), readyForLookup: false, at: 1), [])
        XCTAssertEqual(m.reader(snap(), readyForLookup: true, at: 2).count, 1)
    }

    func testFindingIsHiddenAt05AndShownAt07() {
        play(at: 0)
        m.tick(at: 0) // nothing yet
        XCTAssertEqual(m.tick(at: 0.6).count, 1)
        XCTAssertEqual(m.state(at: 0.6 + 0.5), .hidden)
        XCTAssertEqual(m.state(at: 0.6 + 0.7), .finding(title: "Midnight Signal"))
    }

    func testFindingEndsWhenTheResultArrives() {
        lookedUp(.synced, doneAt: 2)
        XCTAssertEqual(m.state(at: 2), .lyrics)
    }

    // MARK: Results

    func testSyncedShowsLyricsAndNeverHidesWhilePlaying() {
        lookedUp(.synced)
        XCTAssertEqual(m.state(at: 1), .lyrics)
        XCTAssertEqual(m.state(at: 500), .lyrics)
    }

    func testNotTimedNeverHidesWhilePlaying() {
        lookedUp(.notTimed)
        XCTAssertEqual(m.state(at: 500), .notTimed)
    }

    func testNoLyricsHidesAt8s() {
        lookedUp(.notFound, doneAt: 1)
        XCTAssertEqual(m.state(at: 1 + 7.9), .noLyrics(title: "Midnight Signal", artist: "Dummy Artist", instrumental: false))
        XCTAssertEqual(m.state(at: 1 + 8), .hidden)
    }

    func testInstrumentalIsNoLyricsWithTheNote() {
        lookedUp(.instrumental)
        XCTAssertEqual(m.state(at: 2), .noLyrics(title: "Midnight Signal", artist: "Dummy Artist", instrumental: true))
    }

    func testNoLyricsDoesNotLookUpAgain() {
        lookedUp(.notFound)
        XCTAssertEqual(m.tick(at: 100), [])
        XCTAssertEqual(play(at: 101), [])
    }

    func testServiceUnreachableHidesAt8s() {
        lookedUp(.unreachable(retryAfter: 30), doneAt: 1)
        XCTAssertEqual(m.state(at: 8.9), .serviceUnreachable)
        XCTAssertEqual(m.state(at: 9), .hidden)
    }

    func testRetryFiresAt30s() {
        lookedUp(.unreachable(retryAfter: 30), doneAt: 1)
        XCTAssertEqual(m.tick(at: 30.9), [])
        XCTAssertEqual(m.tick(at: 31), [.lookup(m.currentSong!)])
    }

    func testRetryThatSucceedsShowsLyrics() {
        lookedUp(.unreachable(retryAfter: 30), doneAt: 1)
        m.tick(at: 31)
        m.lookupFinished(key: key, outcome: .synced, at: 31.4)
        XCTAssertEqual(m.state(at: 31.4), .lyrics)
    }

    func testLookupOutcomeFromServiceResultUsesRetryAt() {
        let now = Date(timeIntervalSince1970: 1000)
        let o = LookupOutcome(.serviceUnreachable(retryAt: now.addingTimeInterval(45)), now: now)
        XCTAssertEqual(o, .unreachable(retryAfter: 45))
        XCTAssertEqual(LookupOutcome(.synced("[00:01.00]x"), now: now), .synced)
    }

    func testResultForAnotherSongIsIgnored() {
        play(at: 0)
        m.tick(at: 0.6)
        let old = key
        play("Neon Rain", at: 1)
        m.lookupFinished(key: old, outcome: .synced, at: 1.2)
        XCTAssertEqual(m.state(at: 1.2), .hidden)
    }

    // MARK: Pause and resume

    func testPauseShowsNothingPlayingThenHidesAt10s() {
        lookedUp(.synced)
        play(at: 5, playing: false)
        XCTAssertEqual(m.state(at: 5), .nothingPlaying)
        XCTAssertEqual(m.state(at: 14.9), .nothingPlaying)
        XCTAssertEqual(m.state(at: 15), .hidden)
    }

    func testStillPausedKeepsTheOriginalPauseTime() {
        lookedUp(.synced)
        play(at: 5, playing: false)
        play(at: 9, playing: false)
        XCTAssertEqual(m.state(at: 15), .hidden)
    }

    func testPausedAtLaunchShowsNothing() {
        play(at: 0, playing: false)
        XCTAssertEqual(m.state(at: 1), .hidden)
    }

    func testResumeGoesBackToLyricsWithNoNewLookup() {
        lookedUp(.synced)
        play(at: 5, playing: false)
        XCTAssertEqual(play(at: 20), [])
        XCTAssertEqual(m.tick(at: 21), [])
        XCTAssertEqual(m.state(at: 20), .lyrics)
    }

    // MARK: Song change, ads, Chrome

    func testSongChangeResetsEverything() {
        lookedUp(.synced)
        play("Neon Rain", at: 10)
        XCTAssertEqual(m.state(at: 10), .hidden)
        XCTAssertEqual(m.tick(at: 10.5), [], "the new key must settle")
        XCTAssertEqual(m.tick(at: 10.7).first, .lookup(m.currentSong!))
        XCTAssertEqual(m.currentSong?.title, "Neon Rain")
    }

    func testAdHidesAndTheSameSongComesBack() {
        lookedUp(.synced)
        _ = m.reader(.ad, readyForLookup: false, at: 5)
        XCTAssertEqual(m.state(at: 5), .hidden)
        XCTAssertEqual(play(at: 20), [])
        XCTAssertEqual(m.state(at: 20), .lyrics)
    }

    func testWaitingForChromeStays() {
        _ = m.reader(.javascriptOff, readyForLookup: false, at: 0)
        XCTAssertEqual(m.state(at: 0), .waitingForChrome(.javascriptOff))
        XCTAssertEqual(m.state(at: 10_000), .waitingForChrome(.javascriptOff))
        _ = m.reader(.automationDenied, readyForLookup: false, at: 1)
        XCTAssertEqual(m.state(at: 1), .waitingForChrome(.automationDenied))
    }

    func testChromeNotRunningOrNoTabHides() {
        lookedUp(.synced)
        _ = m.reader(.chromeNotRunning, readyForLookup: false, at: 5)
        XCTAssertEqual(m.state(at: 5), .hidden)
        XCTAssertNil(m.currentSong)
        lookedUp(.synced)
        _ = m.reader(.noMusicTab, readyForLookup: false, at: 5)
        XCTAssertEqual(m.state(at: 5), .hidden)
    }

    func testTransientErrorKeepsTheState() {
        lookedUp(.synced)
        _ = m.reader(.transientError, readyForLookup: false, at: 5)
        XCTAssertEqual(m.state(at: 5), .lyrics)
    }

    // MARK: Deadlines

    func testNextDeadlineCoversEveryTimer() {
        play(at: 0)
        XCTAssertEqual(m.nextDeadline(after: 0) ?? 0, 0.6, accuracy: 1e-9)
        m.tick(at: 0.6)
        XCTAssertEqual(m.nextDeadline(after: 0.6) ?? 0, 1.21, accuracy: 1e-9)
        m.lookupFinished(key: key, outcome: .unreachable(retryAfter: 30), at: 1)
        XCTAssertEqual(m.nextDeadline(after: 1) ?? 0, 9, accuracy: 1e-9)
        XCTAssertEqual(m.nextDeadline(after: 9) ?? 0, 31, accuracy: 1e-9)
    }

    func testNoDeadlineWhileShowingLyrics() {
        lookedUp(.synced)
        XCTAssertNil(m.nextDeadline(after: 2))
    }
}
