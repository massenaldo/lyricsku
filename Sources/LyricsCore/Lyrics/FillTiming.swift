import Foundation

/// Line-level karaoke fill (spec 6.3). Pure.
public enum FillTiming {
    public struct Window: Equatable, Sendable {
        public var start: Double
        public var end: Double
    }

    /// The fill window for line `index`. `duration` is the song length, used as the next start for
    /// the last line. Nil for an instrumental break.
    public static func window(for index: Int, in timeline: LyricsTimeline, duration: Double?) -> Window? {
        let line = timeline.lines[index]
        guard !line.isBreak else { return nil }

        let lineStart = timeline.startTime(of: index)
        let nextStart: Double
        if index + 1 < timeline.lines.count {
            nextStart = timeline.startTime(of: index + 1)
        } else if let duration, duration > lineStart {
            nextStart = duration
        } else {
            nextStart = .infinity // the long-line cap below bounds it
        }

        var start = lineStart + 0.35
        var end = nextStart - 0.2
        if end - start < 0.4 {
            start = lineStart
            end = nextStart
        }
        let cap = max(3.0, 0.15 * Double(line.text.count))
        end = min(end, start + cap)
        return Window(start: start, end: end)
    }

    /// Fill amount 0...1 for line `index` at `position`.
    public static func fill(for index: Int, in timeline: LyricsTimeline, position: Double, duration: Double?) -> Double {
        guard let w = window(for: index, in: timeline, duration: duration) else { return 0 }
        guard w.end > w.start else { return position >= w.end ? 1 : 0 }
        return min(1, max(0, (position - w.start) / (w.end - w.start)))
    }

    /// Fill for whatever line plays at `position`. 0 before the first line.
    public static func currentFill(in timeline: LyricsTimeline, position: Double, duration: Double?) -> Double {
        guard let i = timeline.index(at: position) else { return 0 }
        return fill(for: i, in: timeline, position: position, duration: duration)
    }
}
