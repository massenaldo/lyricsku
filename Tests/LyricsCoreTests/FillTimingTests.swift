import XCTest
@testable import LyricsCore

final class FillTimingTests: XCTestCase {
    /// 30 characters, so the long-line cap is max(3, 4.5) = 4.5 s.
    let thirty = String(repeating: "la ", count: 10).trimmingCharacters(in: .whitespaces) + "!"

    func makeTimeline(offset: Double = 0) -> LyricsTimeline {
        LyricsTimeline(lines: [
            LyricLine(time: 10, text: thirty),   // 0: normal, next at 14
            LyricLine(time: 14, text: thirty),   // 1
            LyricLine(time: 20, text: "Short"),  // 2: short, next at 20.7
            LyricLine(time: 20.7, text: thirty), // 3: long gap until 50 -> capped
            LyricLine(time: 50, text: ""),       // 4: instrumental break
            LyricLine(time: 60, text: thirty),   // 5: last line
        ], offset: offset)
    }

    func testFixtureStringIsThirtyCharacters() {
        XCTAssertEqual(thirty.count, 30)
    }

    func testNormalLineWindow() throws {
        let w = try XCTUnwrap(FillTiming.window(for: 0, in: makeTimeline(), duration: 200))
        XCTAssertEqual(w.start, 10.35, accuracy: 1e-9)
        XCTAssertEqual(w.end, 13.8, accuracy: 1e-9)
    }

    func testNormalLineFillIsLinear() {
        let t = makeTimeline()
        XCTAssertEqual(FillTiming.fill(for: 0, in: t, position: 10.2, duration: 200), 0)
        XCTAssertEqual(FillTiming.fill(for: 0, in: t, position: 12.075, duration: 200), 0.5, accuracy: 1e-9)
        XCTAssertEqual(FillTiming.fill(for: 0, in: t, position: 13.9, duration: 200), 1)
    }

    func testShortLineUsesWholeLine() throws {
        let w = try XCTUnwrap(FillTiming.window(for: 2, in: makeTimeline(), duration: 200))
        XCTAssertEqual(w.start, 20, accuracy: 1e-9)
        XCTAssertEqual(w.end, 20.7, accuracy: 1e-9)
        XCTAssertEqual(FillTiming.fill(for: 2, in: makeTimeline(), position: 20.35, duration: 200), 0.5, accuracy: 1e-9)
    }

    func testLongLineIsCapped() throws {
        let w = try XCTUnwrap(FillTiming.window(for: 3, in: makeTimeline(), duration: 200))
        XCTAssertEqual(w.start, 21.05, accuracy: 1e-9)
        XCTAssertEqual(w.end, 25.55, accuracy: 1e-9) // 21.05 + 4.5, not 49.8
        XCTAssertEqual(FillTiming.fill(for: 3, in: makeTimeline(), position: 30, duration: 200), 1)
    }

    func testShortTextCapIsAtLeastThreeSeconds() throws {
        let t = LyricsTimeline(lines: [LyricLine(time: 0, text: "Hi"), LyricLine(time: 30, text: "x")])
        let w = try XCTUnwrap(FillTiming.window(for: 0, in: t, duration: nil))
        XCTAssertEqual(w.end - w.start, 3, accuracy: 1e-9)
    }

    func testLastLineUsesDuration() throws {
        let w = try XCTUnwrap(FillTiming.window(for: 5, in: makeTimeline(), duration: 64))
        XCTAssertEqual(w.start, 60.35, accuracy: 1e-9)
        XCTAssertEqual(w.end, 63.8, accuracy: 1e-9)
    }

    func testLastLineWithoutDurationFallsBackToCap() throws {
        let w = try XCTUnwrap(FillTiming.window(for: 5, in: makeTimeline(), duration: nil))
        XCTAssertEqual(w.end, 64.85, accuracy: 1e-9)
    }

    func testBeforeFirstLineFillIsZero() {
        let t = makeTimeline()
        XCTAssertNil(t.index(at: 5))
        XCTAssertEqual(FillTiming.currentFill(in: t, position: 5, duration: 200), 0)
    }

    func testInstrumentalBreakHasNoFill() {
        let t = makeTimeline()
        XCTAssertNil(FillTiming.window(for: 4, in: t, duration: 200))
        XCTAssertEqual(FillTiming.currentFill(in: t, position: 55, duration: 200), 0)
    }

    func testOffsetShiftsTheWindow() throws {
        let w = try XCTUnwrap(FillTiming.window(for: 0, in: makeTimeline(offset: 1), duration: 200))
        XCTAssertEqual(w.start, 11.35, accuracy: 1e-9)
        XCTAssertEqual(w.end, 14.8, accuracy: 1e-9)
    }

    // MARK: LyricsTimeline.index(at:)

    func testIndexBinarySearch() {
        let t = makeTimeline()
        XCTAssertEqual(t.index(at: 10), 0)
        XCTAssertEqual(t.index(at: 13.99), 0)
        XCTAssertEqual(t.index(at: 14), 1)
        XCTAssertEqual(t.index(at: 20.69), 2)
        XCTAssertEqual(t.index(at: 55), 4)
        XCTAssertEqual(t.index(at: 1000), 5)
    }

    func testIndexAppliesOffset() {
        let later = makeTimeline(offset: 1)
        XCTAssertNil(later.index(at: 10.5))
        XCTAssertEqual(later.index(at: 11), 0)
        let sooner = makeTimeline(offset: -0.5)
        XCTAssertEqual(sooner.index(at: 13.5), 1)
    }

    func testIndexOnEmptyTimeline() {
        XCTAssertNil(LyricsTimeline(lines: []).index(at: 10))
    }

    // MARK: TransitionKind

    func testRollOnlyWhenIndexGoesUpByOne() {
        XCTAssertEqual(TransitionKind.between(3, 4, reduceMotion: false), .roll)
        XCTAssertEqual(TransitionKind.between(nil, 0, reduceMotion: false), .roll)
        XCTAssertEqual(TransitionKind.between(3, 5, reduceMotion: false), .crossfade)
        XCTAssertEqual(TransitionKind.between(4, 3, reduceMotion: false), .crossfade)
        XCTAssertEqual(TransitionKind.between(4, nil, reduceMotion: false), .crossfade)
    }

    func testReduceMotionAlwaysCrossfades() {
        XCTAssertEqual(TransitionKind.between(3, 4, reduceMotion: true), .crossfade)
        XCTAssertEqual(TransitionKind.roll.duration, 0.35)
        XCTAssertEqual(TransitionKind.crossfade.duration, 0.2)
    }
}
