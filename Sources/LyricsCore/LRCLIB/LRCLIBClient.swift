import Foundation

/// One LRCLIB record (the fields LyricsKu uses).
public struct LRCLIBRecord: Codable, Equatable, Sendable {
    public var id: Int?
    public var trackName: String?
    public var artistName: String?
    public var albumName: String?
    public var duration: Double?
    public var instrumental: Bool?
    public var plainLyrics: String?
    public var syncedLyrics: String?

    public init(id: Int? = nil, trackName: String? = nil, artistName: String? = nil, albumName: String? = nil,
                duration: Double? = nil, instrumental: Bool? = nil, plainLyrics: String? = nil,
                syncedLyrics: String? = nil) {
        self.id = id
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.instrumental = instrumental
        self.plainLyrics = plainLyrics
        self.syncedLyrics = syncedLyrics
    }

    public var hasSynced: Bool { !(syncedLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var hasPlain: Bool { !(plainLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var isInstrumental: Bool { instrumental == true }
    /// A record worth showing: synced, plain or marked instrumental.
    public var isUsable: Bool { hasSynced || hasPlain || isInstrumental }
}

public enum LRCLIBError: Error, Equatable {
    /// Network error, timeout, 5xx or 429 (spec 4). `retryAfter` in seconds when the server sent one.
    case unreachable(retryAfter: TimeInterval?)
}

/// HTTPS client for lrclib.net (spec 4). The only network code in LyricsKu.
public struct LRCLIBClient: Sendable {
    public static let baseURL = URL(string: "https://lrclib.net")!
    public static let timeout: TimeInterval = 10

    let session: URLSession
    let userAgent: String
    let now: @Sendable () -> Date

    public init(session: URLSession = .shared,
                userAgent: String = LyricsKuInfo.userAgent(),
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.session = session
        self.userAgent = userAgent
        self.now = now
    }

    /// `GET /api/get`. Nil on 404.
    public func get(_ song: Song, title: String? = nil, artist: String? = nil) async throws -> LRCLIBRecord? {
        var items = [
            ("track_name", title ?? song.title),
            ("artist_name", artist ?? song.artist),
        ]
        if !song.album.isEmpty { items.append(("album_name", song.album)) }
        if let d = Self.wholeSeconds(song.duration) { items.append(("duration", String(d))) }
        let (data, status) = try await send(path: "/api/get", items: items)
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { return nil }
        return try? JSONDecoder().decode(LRCLIBRecord.self, from: data)
    }

    /// `GET /api/search`. Empty on 404 or bad JSON.
    public func search(title: String, artist: String) async throws -> [LRCLIBRecord] {
        let (data, status) = try await send(
            path: "/api/search",
            items: [("track_name", title), ("artist_name", artist)]
        )
        guard (200..<300).contains(status) else { return [] }
        return (try? JSONDecoder().decode([LRCLIBRecord].self, from: data)) ?? []
    }

    /// Duration in whole seconds (rounded), or nil when unknown or not positive.
    static func wholeSeconds(_ duration: Double?) -> Int? {
        guard let duration, duration.isFinite, duration > 0 else { return nil }
        return Int(duration.rounded())
    }

    /// RFC 3986 unreserved characters only, so `+`, `&`, `=` and `/` are always encoded.
    static let queryAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    static func makeURL(path: String, items: [(String, String)]) -> URL {
        let query = items.map { name, value in
            "\(name)=\(value.addingPercentEncoding(withAllowedCharacters: queryAllowed) ?? "")"
        }.joined(separator: "&")
        return URL(string: baseURL.absoluteString + path + "?" + query)!
    }

    private func send(path: String, items: [(String, String)]) async throws -> (Data, Int) {
        var request = URLRequest(url: Self.makeURL(path: path, items: items), timeoutInterval: Self.timeout)
        request.httpMethod = "GET"
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LRCLIBError.unreachable(retryAfter: nil)
        }
        guard let http = response as? HTTPURLResponse else {
            throw LRCLIBError.unreachable(retryAfter: nil)
        }
        if http.statusCode == 429 || (500..<600).contains(http.statusCode) {
            let header = http.value(forHTTPHeaderField: "Retry-After")
            throw LRCLIBError.unreachable(retryAfter: RetryPolicy.parseRetryAfter(header, now: now()))
        }
        return (data, http.statusCode)
    }
}
