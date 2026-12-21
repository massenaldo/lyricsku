import Foundation

public enum LyricsResult: Equatable, Sendable {
    /// Synced LRC text.
    case synced(String)
    /// Plain lyrics only: shown as "Not timed".
    case notTimed(String)
    /// No lyrics, with the note "Instrumental".
    case instrumental
    case notFound
    /// LRCLIB could not be reached. Try again at `retryAt`.
    case serviceUnreachable(retryAt: Date)

    init(record: LRCLIBRecord) {
        if record.hasSynced, let lrc = record.syncedLyrics {
            self = .synced(lrc)
        } else if record.isInstrumental {
            self = .instrumental
        } else if record.hasPlain, let plain = record.plainLyrics {
            self = .notTimed(plain)
        } else {
            self = .notFound
        }
    }
}

/// Lyrics lookup (spec 4): cache, then `/api/get`, then `/api/search`, then the same again with the
/// cleaned title. "Not found" is remembered in memory only, for this session.
public actor LyricsService {
    public static let durationTolerance: Double = 3

    let client: LRCLIBClient
    let cache: LyricsCache
    let now: @Sendable () -> Date
    private var notFound: Set<SongKey> = []

    public init(client: LRCLIBClient, cache: LyricsCache, now: @escaping @Sendable () -> Date = { Date() }) {
        self.client = client
        self.cache = cache
        self.now = now
    }

    public func lookup(_ song: Song) async -> LyricsResult {
        let key = song.key
        if let entry = cache.load(key) {
            return LyricsResult(record: entry.record)
        }
        if notFound.contains(key) {
            return .notFound
        }

        do {
            var record = try await attempt(song, title: song.title, artist: song.artist)
            if record == nil {
                let title = TitleCleaner.cleanTitle(song.title)
                let artist = TitleCleaner.cleanArtist(song.artist)
                if title != song.title || artist != song.artist {
                    record = try await attempt(song, title: title, artist: artist)
                }
            }
            guard let record else {
                notFound.insert(key)
                return .notFound
            }
            try? cache.store(record, for: key, fetchedAt: now())
            return LyricsResult(record: record)
        } catch LRCLIBError.unreachable(let retryAfter) {
            return .serviceUnreachable(retryAt: RetryPolicy.nextRetry(after: now(), retryAfter: retryAfter))
        } catch {
            return .serviceUnreachable(retryAt: RetryPolicy.nextRetry(after: now()))
        }
    }

    /// `/api/get`, then `/api/search` for one title/artist pair.
    private func attempt(_ song: Song, title: String, artist: String) async throws -> LRCLIBRecord? {
        if let record = try await client.get(song, title: title, artist: artist), record.isUsable {
            return record
        }
        let results = try await client.search(title: title, artist: artist)
        return Self.best(results, duration: song.duration)
    }

    /// Duration within 3 s (if known), synced preferred, then the closest duration.
    static func best(_ records: [LRCLIBRecord], duration: Double?) -> LRCLIBRecord? {
        var candidates = records.filter(\.isUsable)
        if let duration, duration > 0 {
            candidates = candidates.filter {
                guard let d = $0.duration else { return false }
                return abs(d - duration) <= durationTolerance
            }
        }
        func distance(_ r: LRCLIBRecord) -> Double {
            guard let duration, let d = r.duration else { return 0 }
            return abs(d - duration)
        }
        // Stable: equal records keep LRCLIB's order.
        return candidates.enumerated().min { a, b in
            if a.element.hasSynced != b.element.hasSynced { return a.element.hasSynced }
            let da = distance(a.element), db = distance(b.element)
            if da != db { return da < db }
            return a.offset < b.offset
        }?.element
    }
}
