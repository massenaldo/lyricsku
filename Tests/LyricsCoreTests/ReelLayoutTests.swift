import XCTest
@testable import LyricsCore

final class ReelLayoutTests: XCTestCase {
    let lines = (0..<10).map { LyricLine(time: Double($0) * 4, text: "Invented line \($0)") }
    let tolerance = 0.01

    func rows(progress: Double = 1, hover: Double = 0, size: Double = 30, fill: Double = 0,
              current: Int? = 5, lines: [LyricLine]? = nil) -> [Int: RowLayout] {
        let out = ReelLayout.rows(lines: lines ?? self.lines, currentIndex: current, rollProgress: progress,
                                  hoverAmount: hover, size: size, currentFill: fill)
        return Dictionary(uniqueKeysWithValues: out.map { ($0.lineIndex, $0) })
    }

    func assertY(_ r: [Int: RowLayout], _ expected: [Int: Double], file: StaticString = #filePath, line: UInt = #line) {
        for (index, y) in expected {
            guard let row = r[index] else { return XCTFail("missing row \(index)", file: file, line: line) }
            XCTAssertEqual(row.y, y, accuracy: tolerance, "row \(index)", file: file, line: line)
        }
    }

    func assertOpacity(_ r: [Int: RowLayout], _ expected: [Int: Double], file: StaticString = #filePath, line: UInt = #line) {
        for (index, o) in expected {
            guard let row = r[index] else { return XCTFail("missing row \(index)", file: file, line: line) }
            XCTAssertEqual(row.opacity, o, accuracy: tolerance, "row \(index)", file: file, line: line)
        }
    }

    // MARK: Spec 6.2 table, 2-line pill

    func testTwoLineSettled() {
        let r = rows(progress: 1)
        assertY(r, [3: -38, 4: -3, 5: 32, 6: 67, 7: 102])
        assertOpacity(r, [3: 0, 4: 0, 5: 1, 6: 1, 7: 0])
        XCTAssertEqual(r[5]?.role, 0)
    }

    func testTwoLineRollStart() {
        let r = rows(progress: 0)
        assertY(r, [2: -38, 3: -3, 4: 32, 5: 67, 6: 102])
        assertOpacity(r, [3: 0, 4: 1, 5: 1, 6: 0])
        XCTAssertNil(r[7])
    }

    func testTwoLineRollHalfway() {
        let r = rows(progress: 0.5)
        assertY(r, [3: -20.5, 4: 14.5, 5: 49.5, 6: 84.5])
        assertOpacity(r, [3: 0, 4: 0.5, 5: 1, 6: 0.5])
    }

    // MARK: Spec 6.2 table, 3-line hover pill

    func testHoverSettled() {
        let r = rows(progress: 1, hover: 1)
        assertY(r, [3: -9, 4: 26, 5: 62, 6: 97, 7: 132])
        assertOpacity(r, [3: 0, 4: 1, 5: 1, 6: 1, 7: 0])
    }

    func testHoverRollStart() {
        let r = rows(progress: 0, hover: 1)
        assertY(r, [2: -9, 3: 26, 4: 62, 5: 97, 6: 132])
    }

    func testHoverRollHalfway() {
        let r = rows(progress: 0.5, hover: 1)
        assertY(r, [3: 8.5, 4: 44, 5: 79.5, 6: 114.5])
        assertOpacity(r, [3: 0.5, 4: 1, 5: 1, 6: 0.5])
    }

    // MARK: Hover 0.5 (halfway between the columns)

    func testHoverHalfSettled() {
        let r = rows(progress: 1, hover: 0.5)
        assertY(r, [3: -23.5, 4: 11.5, 5: 47, 6: 82, 7: 117])
        assertOpacity(r, [4: 0.5, 5: 1, 6: 1])
    }

    func testHoverHalfRollStart() {
        let r = rows(progress: 0, hover: 0.5)
        assertY(r, [2: -23.5, 3: 11.5, 4: 47, 5: 82])
    }

    func testHoverHalfRollHalfway() {
        let r = rows(progress: 0.5, hover: 0.5)
        assertY(r, [4: 29.25, 5: 64.5])
        assertOpacity(r, [4: 0.75, 5: 1])
    }

    // MARK: Scale, weight, size

    func testScaleByRole() {
        XCTAssertEqual(ReelLayout.scale(forRole: 0), 1, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.scale(forRole: 0.5), 0.8, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.scale(forRole: -1), 0.6, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.scale(forRole: 2), 0.6, accuracy: tolerance)
    }

    func testSemiboldCrossfade() {
        XCTAssertEqual(ReelLayout.semibold(forRole: 0.38), 1, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.semibold(forRole: -0.38), 1, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.semibold(forRole: 0.62), 0, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.semibold(forRole: 0.5), 0.5, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.semibold(forRole: 0), 1, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.semibold(forRole: 1), 0, accuracy: tolerance)
    }

    func testRowsCarryScaleAndSemibold() {
        let r = rows(progress: 0.5)
        XCTAssertEqual(r[5]?.scale ?? 0, 0.8, accuracy: tolerance)
        XCTAssertEqual(r[5]?.semibold ?? -1, 0.5, accuracy: tolerance)
    }

    func testTextSizeScalesPositions() {
        let r = rows(progress: 1, size: 60)
        assertY(r, [4: -6, 5: 64, 6: 134])
        XCTAssertEqual(ReelLayout.pillHeight(hoverAmount: 0, size: 60), 188, accuracy: tolerance)
        XCTAssertEqual(ReelLayout.pillHeight(hoverAmount: 1), 124, accuracy: tolerance)
    }

    // MARK: Colours and fill

    func testColoursSettled() {
        let r = rows(progress: 1, fill: 0.4)
        XCTAssertEqual(r[4]?.sungColor, ReelLayout.previous)
        XCTAssertEqual(r[4]?.fill, 1)
        XCTAssertEqual(r[5]?.sungColor, LyricTheme.white.sung)
        XCTAssertEqual(r[5]?.unsungColor, ReelLayout.unsungCurrent)
        XCTAssertEqual(r[5]?.fill, 0.4)
        XCTAssertEqual(r[6]?.unsungColor, ReelLayout.next)
        XCTAssertEqual(r[6]?.fill, 0)
    }

    func testColoursBlendMidRoll() throws {
        let row = try XCTUnwrap(rows(progress: 0.5)[4]) // sung line at role -0.5
        let expected = LyricTheme.white.sung.mixed(with: ReelLayout.previous, 0.5)
        XCTAssertEqual(row.sungColor.r, expected.r, accuracy: 1e-9)
        XCTAssertEqual(row.sungColor.b, expected.b, accuracy: 1e-9)
    }

    func testThemeColours() {
        XCTAssertEqual(LyricTheme.mint.sung, RGB(hex: 0x86E3CD))
        XCTAssertEqual(LyricTheme.amber.sung, RGB(hex: 0xFFDC94))
        let out = ReelLayout.rows(lines: lines, currentIndex: 5, theme: .mint)
        XCTAssertEqual(out.first { $0.lineIndex == 5 }?.sungColor, LyricTheme.mint.sung)
    }

    // MARK: Before the first line, breaks, edges

    func testBeforeFirstLineShowsPlaceholderThenFirstLine() {
        let r = rows(current: nil)
        XCTAssertEqual(r[-1]?.role, 0)
        XCTAssertEqual(r[-1]?.isBreak, true)
        XCTAssertEqual(r[0]?.role, 1)
        XCTAssertEqual(r[0]?.opacity, 1)
    }

    func testPlaceholderRollsAwayIntoFirstLine() {
        XCTAssertEqual(rows(progress: 0.5, current: 0)[-1]?.role, -0.5)
        XCTAssertNil(rows(progress: 1, current: 0)[-1])
        XCTAssertNil(rows(progress: 0, current: 1)[-1])
    }

    func testInstrumentalBreakRowHasNoFill() {
        var withBreak = lines
        withBreak[5] = LyricLine(time: 20, text: "")
        let r = rows(fill: 0.7, lines: withBreak)
        XCTAssertEqual(r[5]?.isBreak, true)
        XCTAssertEqual(r[5]?.fill, 0)
    }

    func testLastLineHasNoRowsAfterIt() {
        let r = rows(current: 9)
        XCTAssertNotNil(r[9])
        XCTAssertNil(r[10])
        XCTAssertEqual(r.keys.sorted(), [7, 8, 9])
    }

    // MARK: Soft roll curve

    func testSoftRollCurveEnds() {
        XCTAssertEqual(SoftRoll.eased(0), 0, accuracy: 1e-6)
        XCTAssertEqual(SoftRoll.eased(1), 1, accuracy: 1e-6)
    }

    func testSoftRollCurveEasesOutWithoutOvershoot() {
        var last = 0.0
        for step in 1...20 {
            let v = SoftRoll.eased(Double(step) / 20)
            XCTAssertGreaterThanOrEqual(v, last)
            XCTAssertLessThanOrEqual(v, 1 + 1e-9)
            last = v
        }
        XCTAssertGreaterThan(SoftRoll.eased(0.5), 0.8)
    }
}
