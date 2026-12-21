import Foundation

/// An sRGB colour, 0...1 per channel. Foundation only, so no NSColor here.
public struct RGB: Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }

    public init(hex: UInt32) {
        self.init(
            r: Double((hex >> 16) & 0xFF) / 255,
            g: Double((hex >> 8) & 0xFF) / 255,
            b: Double(hex & 0xFF) / 255
        )
    }

    public func mixed(with other: RGB, _ t: Double) -> RGB {
        if t <= 0 { return self }
        if t >= 1 { return other }
        return RGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t)
    }
}

/// Lyric colour themes (spec 6.2).
public enum LyricTheme: String, CaseIterable, Sendable {
    case white, mint, amber

    public var sung: RGB {
        switch self {
        case .white: RGB(hex: 0xFFFFFF)
        case .mint: RGB(hex: 0x86E3CD)
        case .amber: RGB(hex: 0xFFDC94)
        }
    }
}

/// What the view draws for one line of the reel.
public struct RowLayout: Equatable, Sendable {
    /// Line index in the timeline; -1 is the "· · ·" placeholder shown before the first line.
    public var lineIndex: Int
    /// Signed slot: 0 current, -1 previous, +1 next. Fractional during a roll.
    public var role: Double
    /// Centre of the line, in points from the top of the glass.
    public var y: Double
    public var scale: Double
    public var opacity: Double
    /// Opacity of the semibold layer (and the fill layer). The regular layer is `1 - semibold`.
    public var semibold: Double
    /// Instrumental break or the before-first placeholder: draw a dim "· · ·", no fill.
    public var isBreak: Bool
    /// 0...1 left-to-right clip of the sung colour.
    public var fill: Double
    public var sungColor: RGB
    public var unsungColor: RGB
}

/// Pure reel maths (spec 6.2). The view only draws what `rows` returns.
public enum ReelLayout {
    public static let unsungCurrent = RGB(hex: 0xA9ADB3)
    public static let previous = RGB(hex: 0xB4B8BE)
    public static let next = RGB(hex: 0xC9CCD1)

    /// Slot table rows for roles -2...+2 at 30 pt.
    static let yTwoLine: [Double] = [-38, -3, 32, 67, 102]
    static let yHover: [Double] = [-9, 26, 62, 97, 132]
    static let opacityTwoLine: [Double] = [0, 0, 1, 1, 0]
    static let opacityHover: [Double] = [0, 1, 1, 1, 0]

    public static let baseTextSize = 30.0
    public static let pillHeightTwoLine = 94.0
    public static let pillHeightHover = 124.0

    /// Pill height for a hover amount, scaled by text size.
    public static func pillHeight(hoverAmount: Double, size: Double = baseTextSize) -> Double {
        let h = clamp01(hoverAmount)
        return (pillHeightTwoLine + (pillHeightHover - pillHeightTwoLine) * h) * size / baseTextSize
    }

    /// - Parameters:
    ///   - lines: the timeline's lines.
    ///   - currentIndex: the current line, or nil before the first line.
    ///   - rollProgress: eased progress (0...1) of the roll into `currentIndex` from the line before.
    ///     1 when settled. Use `SoftRoll.eased(_:)` on the raw time fraction.
    ///   - hoverAmount: 0 = 2-line pill, 1 = 3-line hover pill.
    ///   - size: text size in points (default 30).
    ///   - currentFill: fill of the current line, from `FillTiming`.
    public static func rows(
        lines: [LyricLine],
        currentIndex: Int?,
        rollProgress: Double = 1,
        hoverAmount: Double = 0,
        size: Double = baseTextSize,
        currentFill: Double = 0,
        theme: LyricTheme = .white
    ) -> [RowLayout] {
        let current = currentIndex ?? -1
        let shift = 1 - clamp01(rollProgress)
        let hover = clamp01(hoverAmount)
        let unit = size / baseTextSize

        var out: [RowLayout] = []
        for index in (current - 3)...(current + 3) {
            guard index >= -1, index < lines.count else { continue }
            // The placeholder shows before the first line, and while it rolls away into line 0.
            if index == -1 && !(current == -1 || (current == 0 && shift > 0)) { continue }
            let role = Double(index - current) + shift
            guard role >= -2, role <= 2 else { continue }

            let y = lerp(table(yTwoLine, role), table(yHover, role), hover) * unit
            let opacity = lerp(table(opacityTwoLine, role), table(opacityHover, role), hover)
            let magnitude = abs(role)
            let isBreak = index == -1 || lines[index].isBreak

            let fill: Double
            let sung: RGB
            let unsung: RGB
            if index < current {
                fill = 1
                sung = theme.sung.mixed(with: previous, min(1, magnitude))
                unsung = sung
            } else {
                fill = index == current ? clamp01(currentFill) : 0
                sung = theme.sung
                unsung = unsungCurrent.mixed(with: next, min(1, max(0, role)))
            }

            out.append(RowLayout(
                lineIndex: index,
                role: role,
                y: y,
                scale: scale(forRole: role),
                opacity: opacity,
                semibold: semibold(forRole: role),
                isBreak: isBreak,
                fill: isBreak ? 0 : fill,
                sungColor: sung,
                unsungColor: unsung
            ))
        }
        return out
    }

    /// `1 - 0.4 × min(1, |role|)`.
    public static func scale(forRole role: Double) -> Double {
        1 - 0.4 * min(1, abs(role))
    }

    /// `clamp((0.62 - |role|) / 0.24)`.
    public static func semibold(forRole role: Double) -> Double {
        clamp01((0.62 - abs(role)) / 0.24)
    }

    /// Piecewise-linear lookup in a 5-row slot table indexed by role -2...+2.
    static func table(_ values: [Double], _ role: Double) -> Double {
        let x = min(2, max(-2, role)) + 2
        let i = min(3, Int(x.rounded(.down)))
        return lerp(values[i], values[i + 1], x - Double(i))
    }

    static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
    static func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }
}

/// The soft-roll curve, cubic-bezier(0.22, 1, 0.36, 1) (spec 6.2).
public enum SoftRoll {
    /// Eased value for a time fraction 0...1.
    public static func eased(_ t: Double) -> Double {
        cubicBezier(x1: 0.22, y1: 1, x2: 0.36, y2: 1, t: t)
    }

    static func cubicBezier(x1: Double, y1: Double, x2: Double, y2: Double, t x: Double) -> Double {
        let x = min(1, max(0, x))
        func bez(_ s: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1 - s
            return 3 * u * u * s * p1 + 3 * u * s * s * p2 + s * s * s
        }
        // Bisection on the x curve (monotonic for these control points).
        var low = 0.0
        var high = 1.0
        var s = x
        for _ in 0..<40 {
            s = (low + high) / 2
            if bez(s, x1, x2) < x { low = s } else { high = s }
        }
        return bez(s, y1, y2)
    }
}
