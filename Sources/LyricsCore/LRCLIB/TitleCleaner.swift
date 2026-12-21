import Foundation

/// Cleans YouTube-style titles for the second LRCLIB try (spec 4, step 4). Pure.
public enum TitleCleaner {
    /// Bracketed tags removed from titles, matched case-insensitively inside `(...)` or `[...]`.
    static let bracketTags = [
        "official video", "official music video", "official audio", "official lyric video",
        "official visualizer", "lyric video", "lyrics video", "lyrics", "lyric", "audio",
        "visualizer", "visualiser", "mv", "m/v", "official mv", "hd", "4k",
    ]

    private static let bracketRegex: NSRegularExpression = {
        let alternatives = bracketTags
            .map(NSRegularExpression.escapedPattern(for:))
            .joined(separator: "|")
        return try! NSRegularExpression(
            pattern: #"\s*[\(\[]\s*(?:"# + alternatives + #")\s*[\)\]]"#,
            options: [.caseInsensitive]
        )
    }()

    /// `(feat. X)`, `[ft X]` anywhere.
    private static let bracketFeatRegex = try! NSRegularExpression(
        pattern: #"\s*[\(\[]\s*(?:feat\.?|ft\.?|featuring)\s[^\)\]]*[\)\]]"#,
        options: [.caseInsensitive]
    )

    /// ` feat. X ...` / ` ft. X ...` to the end of the title.
    private static let trailingFeatRegex = try! NSRegularExpression(
        pattern: #"\s+(?:feat\.?|ft\.?|featuring)\s.*$"#,
        options: [.caseInsensitive]
    )

    public static func cleanTitle(_ title: String) -> String {
        let original = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var s = original
        // "Song | Channel name" -> "Song"
        if let pipe = s.firstIndex(of: "|") {
            s = String(s[..<pipe])
        }
        s = replace(bracketRegex, in: s)
        s = replace(bracketFeatRegex, in: s)
        s = replace(trailingFeatRegex, in: s)
        s = s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " -–—").union(.whitespaces))
        return s.isEmpty ? original : s
    }

    /// Drops the " - Topic" suffix of auto-generated YouTube channels.
    public static func cleanArtist(_ artist: String) -> String {
        let original = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = " - topic"
        guard original.lowercased().hasSuffix(suffix) else { return original }
        let cleaned = String(original.dropLast(suffix.count)).trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? original : cleaned
    }

    private static func replace(_ regex: NSRegularExpression, in s: String) -> String {
        regex.stringByReplacingMatches(
            in: s,
            range: NSRange(s.startIndex..., in: s),
            withTemplate: ""
        )
    }
}
