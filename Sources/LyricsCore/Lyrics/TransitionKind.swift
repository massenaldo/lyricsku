import Foundation

/// How the reel moves when the current line changes (spec 6.2).
public enum TransitionKind: Equatable, Sendable {
    /// Soft roll: 350 ms, cubic-bezier(0.22, 1, 0.36, 1).
    case roll
    /// 200 ms crossfade to the new layout.
    case crossfade

    public static let rollDuration = 0.35
    public static let crossfadeDuration = 0.2

    public var duration: Double {
        self == .roll ? Self.rollDuration : Self.crossfadeDuration
    }

    /// `.roll` only when the index goes up by exactly 1 and Reduce Motion is off.
    /// A nil index means "before the first line" and counts as -1.
    public static func between(_ old: Int?, _ new: Int?, reduceMotion: Bool) -> TransitionKind {
        guard !reduceMotion else { return .crossfade }
        return (new ?? -1) == (old ?? -1) + 1 ? .roll : .crossfade
    }
}
