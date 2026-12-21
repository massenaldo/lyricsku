import Foundation

/// Turns 400 ms snapshots into a smooth position and spots seeks and song changes (spec 3.5).
/// Pure: every time is monotonic seconds passed in by the caller.
public struct PlaybackClock: Sendable {
    public static let seekThreshold = 0.5
    /// The player bar's seconds trail the video by up to about this much (seen on the owner's Mac).
    public static let barLag = 0.3
    public static let durationWait = 2.0

    public struct Events: Equatable, Sendable {
        public var songChanged = false
        public var seeked = false
    }

    public private(set) var snapshot: PlayerSnapshot?
    private var receivedAt: Double = 0
    public private(set) var songStartedAt: Double?
    /// Where the current song starts inside the stream: `(low, high]`, narrowed with each snapshot.
    public private(set) var streamStart: ClosedRange<Double>?

    public init() {}

    /// Normalised title + artist. Duration is compared separately (see `isNewSong`), so a duration
    /// arriving after load is not a second song change.
    static func identity(_ s: PlayerSnapshot) -> String {
        SongKey(title: s.title, artist: s.artist).id
    }

    static func isNewSong(old: PlayerSnapshot, new: PlayerSnapshot) -> Bool {
        if identity(old) != identity(new) { return true }
        // Same title and artist, but both durations known and different: another version.
        if old.duration > 0, new.duration > 0, old.duration.rounded() != new.duration.rounded() { return true }
        return false
    }

    @discardableResult
    public mutating func update(_ incoming: PlayerSnapshot, at now: Double) -> Events {
        var events = Events()
        let sameSong = snapshot.map { !Self.isNewSong(old: $0, new: incoming) } ?? false
        let new = refine(incoming, sameSong: sameSong)
        if let old = snapshot, !Self.isNewSong(old: old, new: new) {
            let predicted = position(at: now)
            if abs(new.position - predicted) > Self.seekThreshold {
                events.seeked = true
            }
        } else {
            events.songChanged = true
            songStartedAt = now
        }
        snapshot = new
        receivedAt = now
        return events
    }

    /// Interpolated while playing, frozen while paused. Capped at the duration when known.
    public func position(at now: Double) -> Double {
        guard let s = snapshot else { return 0 }
        guard s.isPlaying else { return s.position }
        let p = s.position + max(0, now - receivedAt)
        return s.duration > 0 ? min(p, s.duration) : p
    }

    /// True once the duration is known, or 2 s after the song change (then search without it).
    public func isReadyForLookup(at now: Double) -> Bool {
        guard let s = snapshot, !s.title.isEmpty, let start = songStartedAt else { return false }
        return s.duration > 0 || now - start >= Self.durationWait
    }

    /// Narrows the song's start inside the stream and replaces the whole-second position with
    /// `streamTime − start` (spec 3.5). Snapshots without a stream time pass through unchanged.
    mutating func refine(_ s: PlayerSnapshot, sameSong: Bool) -> PlayerSnapshot {
        guard let stream = s.streamTime else {
            streamStart = nil
            return s
        }
        // spos is floor(song position − lag) with lag in [0, barLag],
        // so start ∈ (stream − spos − 1 − barLag, stream − spos].
        let sample = (stream - s.position - 1 - Self.barLag)...(stream - s.position)
        if sameSong, let known = streamStart, known.overlaps(sample) {
            streamStart = max(known.lowerBound, sample.lowerBound)...min(known.upperBound, sample.upperBound)
        } else {
            streamStart = sample
        }
        var out = s
        let start = (streamStart!.lowerBound + streamStart!.upperBound) / 2
        out.position = max(0, stream - start)
        if out.duration > 0 { out.position = min(out.position, out.duration) }
        return out
    }

    public mutating func reset() {
        streamStart = nil
        snapshot = nil
        songStartedAt = nil
    }
}
