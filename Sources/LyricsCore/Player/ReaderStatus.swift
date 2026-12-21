import Foundation

/// What the Chrome reader sees (spec 3.3).
public enum ReaderStatus: Equatable, Sendable {
    case chromeNotRunning
    case automationDenied
    case javascriptOff
    case noMusicTab
    /// Timeout, -600, -609 or an unknown error. Callers hold the last state for 3 s (`TransientHold`).
    case transientError
    case ad
    case ok(PlayerSnapshot)

    /// The menu's status line (spec 5 copy). For `ok`, T4 shows playing/paused; T7 adds the lyrics state.
    public var menuLine: String {
        switch self {
        case .chromeNotRunning: "Chrome is not running"
        case .automationDenied: "Allow Automation for Chrome"
        case .javascriptOff: "Turn on JavaScript from Apple Events in Chrome"
        case .noMusicTab, .transientError: "Open music.youtube.com in Chrome"
        case .ad: "Chrome connected · ad playing"
        case .ok(let s) where !s.isReady: "Chrome connected · loading"
        case .ok(let s): s.isPlaying ? "Chrome connected · playing" : "Chrome connected · paused"
        }
    }

    public var snapshot: PlayerSnapshot? {
        if case .ok(let s) = self { return s }
        return nil
    }
}

/// Keeps the last good status for 3 s after a transient error, then reports `noMusicTab` (spec 3.3).
public struct TransientHold: Sendable {
    public static let holdSeconds = 3.0

    private var lastStatus: ReaderStatus = .noMusicTab
    private var lastGoodAt: Double?

    public init() {}

    /// `now` is monotonic seconds.
    public mutating func filter(_ status: ReaderStatus, now: Double) -> ReaderStatus {
        guard status == .transientError else {
            lastStatus = status
            lastGoodAt = now
            return status
        }
        if let at = lastGoodAt, now - at <= Self.holdSeconds {
            return lastStatus
        }
        return .noMusicTab
    }
}
