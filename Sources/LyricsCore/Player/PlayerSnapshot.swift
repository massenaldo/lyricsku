import Foundation

/// What the YouTube Music tab reports (spec 3.4). Page data is untrusted: capped, cleaned, trimmed.
public struct PlayerSnapshot: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    /// Song length in seconds; 0 while loading.
    public var duration: Double
    /// Song position in seconds: the player bar's whole seconds when present, else the video time.
    public var position: Double
    /// The video element's time within YouTube Music's continuous stream, when the player bar gave the
    /// song's own seconds. `PlaybackClock` uses it to make the position precise (spec 3.5).
    public var streamTime: Double?
    public var isPlaying: Bool
    public var isAd: Bool

    public init(title: String, artist: String, album: String = "", duration: Double, position: Double,
                streamTime: Double? = nil, isPlaying: Bool, isAd: Bool = false) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.position = position
        self.streamTime = streamTime
        self.isPlaying = isPlaying
        self.isAd = isAd
    }

    /// An empty title or `dur == 0` means the page is still loading.
    public var isReady: Bool { !title.isEmpty && duration > 0 }

    public var song: Song {
        Song(title: title, artist: artist, album: album, duration: duration > 0 ? duration : nil)
    }

    public static let maxInputBytes = 8 * 1024
    public static let maxFieldLength = 300

    public enum ParseResult: Equatable, Sendable {
        case snapshot(PlayerSnapshot)
        /// The snippet caught a page error (`err`).
        case pageError(String)
        /// Oversize, not JSON, or the wrong shape.
        case invalid
    }

    private struct Raw: Decodable {
        var v: Int?
        var title: String?
        var artist: String?
        var album: String?
        var byline: String?
        var dur: Double?
        var pos: Double?
        var spos: Double?
        var sdur: Double?
        var playing: Bool?
        var ad: Bool?
        var err: String?
    }

    public static func parse(json: String) -> ParseResult {
        guard json.utf8.count <= maxInputBytes, let data = json.data(using: .utf8) else { return .invalid }
        guard let raw = try? JSONDecoder().decode(Raw.self, from: data) else { return .invalid }
        if let err = raw.err {
            return .pageError(clean(err))
        }
        guard raw.v == 1 else { return .invalid }

        var artist = clean(raw.artist ?? "")
        var album = clean(raw.album ?? "")
        if artist.isEmpty {
            let fromByline = Self.byline(clean(raw.byline ?? ""))
            artist = fromByline.artist
            if album.isEmpty { album = fromByline.album }
        }
        // The player bar's song time wins over the stream's video time (spec 3.4).
        let songSeconds = raw.spos.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        let songLength = raw.sdur.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        return .snapshot(PlayerSnapshot(
            title: clean(raw.title ?? ""),
            artist: artist,
            album: album,
            duration: songLength ?? finite(raw.dur),
            position: songSeconds ?? finite(raw.pos),
            streamTime: songSeconds == nil ? nil : finite(raw.pos),
            isPlaying: raw.playing ?? false,
            isAd: raw.ad ?? false
        ))
    }

    /// "Artist • Album • 2021" -> (Artist, Album). "Artist • 1.2M views" -> (Artist, "").
    static func byline(_ text: String) -> (artist: String, album: String) {
        let parts = text.split(separator: "•").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let artist = parts.first else { return ("", "") }
        guard parts.count >= 2 else { return (artist, "") }
        let second = parts[1]
        let lower = second.lowercased()
        let looksLikeStat = lower.contains("views") || lower.contains("likes") || second.allSatisfy(\.isNumber)
        return (artist, looksLikeStat ? "" : second)
    }

    /// Strips control characters, collapses whitespace, caps the length.
    static func clean(_ s: String) -> String {
        let scalars = s.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : Character($0) }
        let collapsed = String(scalars).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(collapsed.prefix(maxFieldLength))
    }

    static func finite(_ d: Double?) -> Double {
        guard let d, d.isFinite, d >= 0 else { return 0 }
        return d
    }
}
