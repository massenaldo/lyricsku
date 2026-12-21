import XCTest
@testable import LyricsCore

final class PlaybackClockTests: XCTestCase {
    func snap(_ title: String = "Midnight Signal", pos: Double, playing: Bool = true, dur: Double = 200,
              artist: String = "Dummy Artist") -> PlayerSnapshot {
        PlayerSnapshot(title: title, artist: artist, duration: dur, position: pos, isPlaying: playing)
    }

    func testInterpolatesWhilePlaying() {
        var c = PlaybackClock()
        c.update(snap(pos: 10), at: 100)
        XCTAssertEqual(c.position(at: 100), 10, accuracy: 1e-9)
        XCTAssertEqual(c.position(at: 100.25), 10.25, accuracy: 1e-9)
        XCTAssertEqual(c.position(at: 101.7), 11.7, accuracy: 1e-9)
    }

    func testFrozenWhilePaused() {
        var c = PlaybackClock()
        c.update(snap(pos: 10, playing: false), at: 100)
        XCTAssertEqual(c.position(at: 105), 10, accuracy: 1e-9)
    }

    func testCappedAtDuration() {
        var c = PlaybackClock()
        c.update(snap(pos: 199, dur: 200), at: 0)
        XCTAssertEqual(c.position(at: 10), 200, accuracy: 1e-9)
    }

    func testNormalPollIsNotASeek() {
        var c = PlaybackClock()
        c.update(snap(pos: 10), at: 100)
        let e = c.update(snap(pos: 10.45), at: 100.4)
        XCTAssertFalse(e.seeked)
        XCTAssertFalse(e.songChanged)
    }

    func testSeekForwardDetected() {
        var c = PlaybackClock()
        c.update(snap(pos: 10), at: 100)
        let e = c.update(snap(pos: 60), at: 100.4)
        XCTAssertTrue(e.seeked)
        XCTAssertEqual(c.position(at: 100.4), 60, accuracy: 1e-9)
    }

    func testSeekBackwardDetected() {
        var c = PlaybackClock()
        c.update(snap(pos: 60), at: 100)
        XCTAssertTrue(c.update(snap(pos: 59.3), at: 100.4).seeked)
    }

    func testJustUnderHalfSecondIsNotASeek() {
        var c = PlaybackClock()
        c.update(snap(pos: 10, playing: false), at: 100)
        XCTAssertFalse(c.update(snap(pos: 10.49, playing: false), at: 100.4).seeked)
    }

    func testFirstSnapshotIsASongChange() {
        var c = PlaybackClock()
        XCTAssertTrue(c.update(snap(pos: 0), at: 0).songChanged)
    }

    func testSongChangeOnNewTitle() {
        var c = PlaybackClock()
        c.update(snap(pos: 100), at: 0)
        let e = c.update(snap("Neon Rain", pos: 0), at: 0.4)
        XCTAssertTrue(e.songChanged)
        XCTAssertFalse(e.seeked)
    }

    func testSongChangeOnDifferentKnownDuration() {
        var c = PlaybackClock()
        c.update(snap(pos: 5, dur: 200), at: 0)
        XCTAssertTrue(c.update(snap(pos: 5.4, dur: 260), at: 0.4).songChanged)
    }

    func testDurationArrivingIsNotASongChange() {
        var c = PlaybackClock()
        c.update(snap(pos: 0, playing: false, dur: 0), at: 0)
        XCTAssertFalse(c.update(snap(pos: 0, playing: false, dur: 200), at: 0.4).songChanged)
    }

    func testTitleCaseAndSpacesAreTheSameSong() {
        var c = PlaybackClock()
        c.update(snap(pos: 5), at: 0)
        XCTAssertFalse(c.update(snap("midnight  signal", pos: 5.4), at: 0.4).songChanged)
    }

    func testWaitsUpToTwoSecondsForDuration() {
        var c = PlaybackClock()
        c.update(snap(pos: 0, dur: 0), at: 10)
        XCTAssertFalse(c.isReadyForLookup(at: 10))
        XCTAssertFalse(c.isReadyForLookup(at: 11.9))
        XCTAssertTrue(c.isReadyForLookup(at: 12))
    }

    func testReadyAtOnceWhenDurationKnown() {
        var c = PlaybackClock()
        c.update(snap(pos: 0, dur: 200), at: 10)
        XCTAssertTrue(c.isReadyForLookup(at: 10))
    }

    func testDurationArrivesWithinTheWait() {
        var c = PlaybackClock()
        c.update(snap(pos: 0, dur: 0), at: 10)
        c.update(snap(pos: 0.4, dur: 200), at: 10.4)
        XCTAssertTrue(c.isReadyForLookup(at: 10.4))
    }

    func testResetForgetsTheSong() {
        var c = PlaybackClock()
        c.update(snap(pos: 5), at: 0)
        c.reset()
        XCTAssertEqual(c.position(at: 1), 0)
        XCTAssertTrue(c.update(snap(pos: 5), at: 2).songChanged)
    }
}
