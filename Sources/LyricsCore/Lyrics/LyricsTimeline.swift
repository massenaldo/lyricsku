import Foundation

/// Synced lyrics for one song plus the owner's per-song sync offset.
public struct LyricsTimeline: Equatable, Sendable {
    public let lines: [LyricLine]
    /// Seconds. Positive = lyrics come later ("Lyrics come too early: press +0.5 s", spec 8).
    public var offset: Double

    public init(lines: [LyricLine], offset: Double = 0) {
        self.lines = lines
        self.offset = offset
    }

    public init(lrc: String, offset: Double = 0) {
        self.init(lines: LRCParser.parse(lrc).lines, offset: offset)
    }

    /// Start time of line `index` with the offset applied.
    public func startTime(of index: Int) -> Double {
        lines[index].time + offset
    }

    /// Index of the line playing at `position` (seconds), or nil before the first line.
    /// Binary search over the sorted lines.
    public func index(at position: Double) -> Int? {
        var low = 0
        var high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if startTime(of: mid) <= position {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low == 0 ? nil : low - 1
    }
}
