import Foundation

/// What the overlay shows (spec section 5).
public enum OverlayState: Equatable, Sendable {
    case hidden
    /// Synced lyrics: the reel.
    case lyrics
    /// Plain lyrics only: "Not timed" chip + the first lines.
    case notTimed
    /// A lookup has been running for more than 0.6 s.
    case finding(title: String)
    /// The lookup finished with nothing to show.
    case noLyrics(title: String, artist: String, instrumental: Bool)
    case serviceUnreachable
    /// Was playing, now paused or stopped.
    case nothingPlaying
    case waitingForChrome(WaitReason)

    public enum WaitReason: Equatable, Sendable {
        case javascriptOff
        case automationDenied
    }

    public var isVisible: Bool { self != .hidden }
}

/// The result of a lookup, as the state machine needs it.
public enum LookupOutcome: Equatable, Sendable {
    case synced
    case notTimed
    case instrumental
    case notFound
    /// Try again after this many seconds.
    case unreachable(retryAfter: Double)

    public init(_ result: LyricsResult, now: Date = Date()) {
        switch result {
        case .synced: self = .synced
        case .notTimed: self = .notTimed
        case .instrumental: self = .instrumental
        case .notFound: self = .notFound
        case .serviceUnreachable(let at): self = .unreachable(retryAfter: max(0, at.timeIntervalSince(now)))
        }
    }
}

/// Pure and clock-free: every input carries `now` (monotonic seconds), and the timers are "since"
/// timestamps, so tests drive time by hand. The app calls `tick(at:)` at `nextDeadline`.
public struct OverlayStateMachine: Sendable {
    /// A song key must stay the same this long before the lookup (the page reports mixed metadata
    /// while it switches tracks).
    public static let keySettleTime = 0.6
    public static let findingDelay = 0.6
    public static let noLyricsHideAfter = 8.0
    public static let unreachableHideAfter = 8.0
    public static let nothingPlayingHideAfter = 10.0
    public static let retryInterval = 30.0

    /// Side effects for the app to run.
    public enum Command: Equatable, Sendable {
        case lookup(Song)
    }

    // Reader facts
    private var reader: ReaderFacts = .hidden
    private var song: Song?
    private var keySince: Double = 0
    private var readyForLookup = false
    private var isPlaying = false
    private var hasPlayed = false
    private var pausedSince: Double?

    // Lookup facts, for `song` only
    private var lookupStartedAt: Double?
    private var outcome: LookupOutcome?
    private var outcomeAt: Double = 0
    private var retryAt: Double?

    private enum ReaderFacts: Equatable {
        case hidden
        case waiting(OverlayState.WaitReason)
        case song
        case ad
    }

    public init() {}

    /// The song being followed, if any.
    public var currentSong: Song? { song }

    // MARK: Inputs

    /// A reader status. `readyForLookup` comes from `PlaybackClock.isReadyForLookup`.
    public mutating func reader(_ status: ReaderStatus, readyForLookup: Bool, at now: Double) -> [Command] {
        switch status {
        case .transientError:
            return [] // keep showing what was there
        case .ad:
            reader = .ad // hide, but keep the song: the same song carries on after the ad
            return []
        case .chromeNotRunning, .noMusicTab:
            reset()
            reader = .hidden
            return []
        case .javascriptOff:
            reset()
            reader = .waiting(.javascriptOff)
            return []
        case .automationDenied:
            reset()
            reader = .waiting(.automationDenied)
            return []
        case .ok(let snapshot):
            guard !snapshot.title.isEmpty else {
                reader = .hidden
                return []
            }
            reader = .song
            let next = snapshot.song
            if next.key != song?.key {
                reset()
                song = next
                keySince = now
            } else if song?.duration == nil, next.duration != nil {
                song = next // keep the length once it is known
            }
            if snapshot.isPlaying {
                isPlaying = true
                hasPlayed = true
                pausedSince = nil
            } else {
                if isPlaying { pausedSince = now }
                isPlaying = false
            }
            self.readyForLookup = readyForLookup
            return tick(at: now)
        }
    }

    /// A lookup finished. Results for another song are ignored.
    public mutating func lookupFinished(key: SongKey, outcome: LookupOutcome, at now: Double) {
        guard key == song?.key, lookupStartedAt != nil else { return }
        lookupStartedAt = nil
        self.outcome = outcome
        outcomeAt = now
        if case .unreachable(let after) = outcome {
            retryAt = now + max(after, 0)
        } else {
            retryAt = nil
        }
    }

    /// Runs the timers: the settled lookup and the retry.
    public mutating func tick(at now: Double) -> [Command] {
        guard reader == .song, let song, lookupStartedAt == nil, readyForLookup,
              now - keySince >= Self.keySettleTime - 1e-6
        else { return [] }
        if outcome == nil || (retryAt.map { now >= $0 } ?? false) {
            lookupStartedAt = now
            retryAt = nil
            return [.lookup(song)]
        }
        return []
    }

    // MARK: Output

    public func state(at now: Double) -> OverlayState {
        switch reader {
        case .hidden, .ad: return .hidden
        case .waiting(let reason): return .waitingForChrome(reason)
        case .song: break
        }
        guard let song else { return .hidden }
        if !isPlaying {
            guard hasPlayed, let since = pausedSince, now - since < Self.nothingPlayingHideAfter else { return .hidden }
            return .nothingPlaying
        }
        if let started = lookupStartedAt {
            // A retry keeps whatever the last result showed until it is slow.
            return now - started > Self.findingDelay ? .finding(title: song.title) : .hidden
        }
        switch outcome {
        case nil: return .hidden
        case .synced: return .lyrics
        case .notTimed: return .notTimed
        case .instrumental, .notFound:
            guard now - outcomeAt < Self.noLyricsHideAfter else { return .hidden }
            return .noLyrics(title: song.title, artist: song.artist, instrumental: outcome == .instrumental)
        case .unreachable:
            return now - outcomeAt < Self.unreachableHideAfter ? .serviceUnreachable : .hidden
        }
    }

    /// When `tick`/`state` can next change by time alone, so the app can schedule one timer.
    public func nextDeadline(after now: Double) -> Double? {
        var times: [Double] = []
        if reader == .song, lookupStartedAt == nil, outcome == nil, song != nil {
            times.append(keySince + Self.keySettleTime)
        }
        if let started = lookupStartedAt { times.append(started + Self.findingDelay + 0.01) }
        if let retryAt { times.append(retryAt) }
        if let pausedSince { times.append(pausedSince + Self.nothingPlayingHideAfter) }
        switch outcome {
        case .instrumental, .notFound: times.append(outcomeAt + Self.noLyricsHideAfter)
        case .unreachable: times.append(outcomeAt + Self.unreachableHideAfter)
        default: break
        }
        return times.filter { $0 > now }.min()
    }

    private mutating func reset() {
        song = nil
        readyForLookup = false
        isPlaying = false
        hasPlayed = false
        pausedSince = nil
        lookupStartedAt = nil
        outcome = nil
        retryAt = nil
    }
}
