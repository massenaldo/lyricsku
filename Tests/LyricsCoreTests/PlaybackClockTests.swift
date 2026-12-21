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

    // MARK: Song time inside YouTube Music's continuous stream (spec 3.5)

    /// A song that starts at 618.4 s of the stream. The player bar reports floor(song seconds).
    func streamSnap(stream: Double, playing: Bool = true, title: String = "Midnight Signal",
                    start: Double = 618.4, dur: Double = 252) -> PlayerSnapshot {
        PlayerSnapshot(title: title, artist: "Dummy Artist", duration: dur,
                       position: (stream - start).rounded(.down), streamTime: stream, isPlaying: playing)
    }

    func testFirstStreamSampleIsWithinHalfASecond() {
        var c = PlaybackClock()
        c.update(streamSnap(stream: 771.2), at: 0)
        XCTAssertEqual(c.position(at: 0), 771.2 - 618.4, accuracy: 0.5)
    }

    func testStreamSamplesNarrowToPrecisePosition() {
        var c = PlaybackClock()
        // Polls every 0.4 s land at different fractions of a second, so the interval narrows.
        var t = 0.0
        for stream in stride(from: 771.03, to: 776.0, by: 0.4) {
            c.update(streamSnap(stream: stream), at: t)
            t += 0.4
        }
        let width = (c.streamStart?.upperBound ?? 9) - (c.streamStart?.lowerBound ?? 0)
        // Even 0.4 s polls hit 5 phases of a second: at most 0.2 s wide, plus the bar-lag allowance.
        XCTAssertLessThan(width, 0.2 + PlaybackClock.barLag + 0.01)
        XCTAssertEqual(c.position(at: t - 0.4), (775.83 - 618.4), accuracy: 0.26)
    }

    func testNarrowingIsNotASeek() {
        var c = PlaybackClock()
        var t = 0.0
        for stream in stride(from: 771.03, to: 776.0, by: 0.4) {
            XCTAssertFalse(c.update(streamSnap(stream: stream), at: t).seeked)
            t += 0.4
        }
    }

    func testNextSongInStreamRestartsTheInterval() {
        var c = PlaybackClock()
        c.update(streamSnap(stream: 869.0), at: 0)
        let e = c.update(streamSnap(stream: 871.0, title: "Neon Rain", start: 870.1, dur: 210), at: 2)
        XCTAssertTrue(e.songChanged)
        XCTAssertEqual(c.position(at: 2), 0.9, accuracy: 0.5)
    }

    func testSeekWithinSongKeepsTheSameStart() {
        var c = PlaybackClock()
        c.update(streamSnap(stream: 700.3), at: 0)
        let e = c.update(streamSnap(stream: 760.3), at: 0.4)
        XCTAssertTrue(e.seeked)
        XCTAssertEqual(c.position(at: 0.4), 141.9, accuracy: 0.5)
    }

    func testStreamTimeDurationIsTheSong() {
        var c = PlaybackClock()
        c.update(streamSnap(stream: 771.2), at: 0)
        XCTAssertEqual(c.snapshot?.duration, 252)
        XCTAssertTrue(c.isReadyForLookup(at: 0))
    }

    /// Real samples from the owner's Mac: the bar's seconds lag the video a little, so raw intervals
    /// disagree by ~0.05 s. That must not read as a seek.
    func testLaggingPlayerBarIsNotASeek() {
        let samples: [(Double, Double)] = [
            (1027.092607, 156), (1027.592289, 157), (1028.045065, 157), (1028.498207, 158),
            (1028.94455, 158), (1029.395008, 159), (1029.845625, 159), (1030.458788, 160),
            (1030.905484, 160), (1031.359096, 161), (1031.807479, 161), (1032.259762, 161),
            (1032.709101, 162), (1033.159127, 162), (1033.771276, 163), (1034.209144, 164),
            (1034.6592, 164), (1035.108382, 164), (1035.561364, 165),
        ]
        var c = PlaybackClock()
        var t = 0.0
        for (stream, spos) in samples {
            let snap = PlayerSnapshot(title: "Midnight Signal", artist: "Dummy Artist", duration: 252,
                                      position: spos, streamTime: stream, isPlaying: true)
            XCTAssertFalse(c.update(snap, at: t).seeked, "at stream \(stream)")
            t += 0.45
        }
        // The song started at about 870.2 s of the stream.
        XCTAssertEqual(c.position(at: t - 0.45), 1035.561364 - 870.2, accuracy: 0.2)
    }
}
