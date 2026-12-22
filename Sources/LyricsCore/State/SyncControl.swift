import Foundation

/// What the hover strip's sync stepper shows and when it is usable. The per-song value itself
/// lives in `OffsetStore`; this is the wording, the disabled rules and the "Saved" timer.
public enum SyncControl {
    // MARK: Text

    /// "+0.5 s", "−1.0 s" (U+2212), and "0.0 s" for zero.
    public static func valueText(_ seconds: Double) -> String {
        let tenths = (abs(seconds) * 10).rounded()
        if tenths == 0 { return "0.0 s" }
        return String(format: "%@%.1f s", seconds < 0 ? "−" : "+", tenths / 10)
    }

    /// The value cell: "Reset" while pointed at and not zero, otherwise the value.
    public static func valueCellText(_ seconds: Double, pointed: Bool) -> String {
        pointed && valueText(seconds) != "0.0 s" ? "Reset" : valueText(seconds)
    }

    public static func label(saved: Bool) -> String { saved ? "Saved" : "Sync" }

    /// For VoiceOver: "plus 0.5 seconds", "minus 1.5 seconds", "0 seconds".
    public static func spokenValue(_ seconds: Double) -> String {
        let tenths = (abs(seconds) * 10).rounded()
        if tenths == 0 { return "0 seconds" }
        return String(format: "%@ %.1f seconds", seconds < 0 ? "minus" : "plus", tenths / 10)
    }

    public static func valueAccessibilityLabel(_ seconds: Double) -> String {
        valueText(seconds) == "0.0 s"
            ? "Sync offset 0 seconds"
            : "Sync offset \(spokenValue(seconds)), saved for this song. Reset to 0"
    }

    public static func announcement(_ seconds: Double) -> String {
        "Saved, \(spokenValue(seconds))"
    }

    // MARK: Limits

    public static func canDecrease(_ seconds: Double) -> Bool { seconds > -OffsetStore.limit }
    public static func canIncrease(_ seconds: Double) -> Bool { seconds < OffsetStore.limit }

    // MARK: Availability

    public enum Availability: Equatable, Sendable {
        case enabled
        /// Plain lyrics only.
        case needsTimedLyrics
        /// Nothing playing, still looking, no lyrics, or no song.
        case needsSong

        public var isEnabled: Bool { self == .enabled }

        /// The help tag that explains a disabled stepper.
        public var helpText: String? {
            switch self {
            case .enabled: nil
            case .needsTimedLyrics: "Sync needs timed lyrics"
            case .needsSong: "Play a song with timed lyrics to adjust sync"
            }
        }
    }

    /// Enabled only for synced lyrics of a known song.
    public static func availability(state: OverlayState, hasSong: Bool) -> Availability {
        guard hasSong else { return .needsSong }
        switch state {
        case .lyrics: return .enabled
        case .notTimed: return .needsTimedLyrics
        default: return .needsSong
        }
    }

    // MARK: "Saved" feedback

    /// "Saved" for 1.5 s and the value highlight for 0.6 s after the last press. Time is passed in.
    public struct Feedback: Equatable, Sendable {
        public static let savedDuration = 1.5
        public static let highlightDuration = 0.6

        private var lastPress: Double?

        public init() {}

        public mutating func press(at now: Double) { lastPress = now }

        public func isSaved(at now: Double) -> Bool { isWithin(Self.savedDuration, at: now) }
        public func isHighlighted(at now: Double) -> Bool { isWithin(Self.highlightDuration, at: now) }

        private func isWithin(_ duration: Double, at now: Double) -> Bool {
            guard let lastPress else { return false }
            return now - lastPress < duration
        }
    }
}
