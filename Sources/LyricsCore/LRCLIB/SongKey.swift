import Foundation

/// The song being looked up, as read from the player.
public struct Song: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    /// Seconds, when known.
    public var duration: Double?

    public init(title: String, artist: String, album: String = "", duration: Double? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
    }

    public var key: SongKey { SongKey(title: title, artist: artist, album: album) }
}

/// Identifies a song for the cache, the offsets and "same song" checks.
/// Duration is left out, so the key does not change while the player is still loading it.
public struct SongKey: Hashable, Sendable {
    /// `artist|title|album`, trimmed, lower-cased, with runs of spaces collapsed.
    public let id: String

    public init(title: String, artist: String, album: String = "") {
        id = [artist, title, album].map(Self.normalise).joined(separator: "|")
    }

    static func normalise(_ s: String) -> String {
        s.lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// FNV-1a 64-bit over the UTF-8 bytes of `id`, as 16 lower-case hex digits.
    public var hash64: String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in id.utf8 {
            h ^= UInt64(byte)
            h = h &* 0x0000_0100_0000_01b3
        }
        let hex = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    /// Filename-safe slug, at most 60 characters: ASCII letters and digits, the rest become "-".
    public var slug: String {
        var out = ""
        var lastDash = true
        for scalar in id.unicodeScalars {
            if scalar.isASCII, CharacterSet.alphanumerics.contains(scalar) {
                out.unicodeScalars.append(scalar)
                lastDash = false
            } else if !lastDash {
                out.append("-")
                lastDash = true
            }
        }
        while out.hasSuffix("-") { out.removeLast() }
        let capped = String(out.prefix(60))
        return capped.hasSuffix("-") ? String(capped.dropLast()) : capped
    }

    /// `<slug>-<hash>.json`. Never contains a raw title, so no path traversal.
    public var cacheFileName: String {
        slug.isEmpty ? "\(hash64).json" : "\(slug)-\(hash64).json"
    }
}
