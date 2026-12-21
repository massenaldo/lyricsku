import Foundation

/// One timed line of lyrics. Empty `text` = instrumental break (spec 4.1).
public struct LyricLine: Equatable, Sendable {
    public var time: Double
    public var text: String

    public init(time: Double, text: String) {
        self.time = time
        self.text = text
    }

    public var isBreak: Bool { text.isEmpty }
}

public struct ParsedLRC: Equatable, Sendable {
    /// Sorted by time (stable). The `[offset:]` tag is already applied.
    public var lines: [LyricLine]
    /// Metadata tags such as `ar`, `ti`, `al`, `length`, `by`, `offset` (lower-cased keys).
    public var metadata: [String: String]
}

/// Line-level LRC parser (spec 4.1). Pure.
public enum LRCParser {
    public static func parse(_ input: String) -> ParsedLRC {
        var text = input
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }

        var metadata: [String: String] = [:]
        var stamped: [(time: Double, order: Int, text: String)] = []
        var order = 0

        for rawLine in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            var rest = Substring(rawLine)
            var times: [Double] = []

            // Leading tags: [mm:ss.xx] stamps, or one metadata tag.
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let body = rest[rest.index(after: rest.startIndex)..<close]
                if let t = parseStamp(body) {
                    times.append(t)
                    rest = rest[rest.index(after: close)...]
                } else if times.isEmpty, let (key, value) = parseMetadata(body) {
                    metadata[key] = value
                    rest = ""
                    break
                } else {
                    break
                }
            }
            guard !times.isEmpty else { continue } // garbage or metadata line

            let lyric = clean(String(rest))
            for t in times {
                stamped.append((t, order, lyric))
                order += 1
            }
        }

        let offset = metadata["offset"].flatMap { Double($0.replacingOccurrences(of: "+", with: "")) } ?? 0
        // LRC convention: a positive offset makes the lyrics appear sooner.
        let lines = stamped
            .sorted { $0.time != $1.time ? $0.time < $1.time : $0.order < $1.order }
            .map { LyricLine(time: max(0, $0.time - offset / 1000), text: $0.text) }
        return ParsedLRC(lines: lines, metadata: metadata)
    }

    /// `mm:ss`, `mm:ss.xx`, `mm:ss.xxx` (also `:` as the fraction separator). Seconds, or nil.
    static func parseStamp(_ body: Substring) -> Double? {
        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3,
              let minutes = Int(parts[0]), minutes >= 0,
              parts[0].allSatisfy(\.isASCII) else { return nil }
        var secondsPart = String(parts[1])
        if parts.count == 3 { secondsPart += "." + parts[2] }
        let pieces = secondsPart.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count <= 2,
              pieces[0].count == 2, let seconds = Int(pieces[0]), seconds < 60 else { return nil }
        var fraction = 0.0
        if pieces.count == 2 {
            let digits = pieces[1]
            guard (1...3).contains(digits.count), let f = Int(digits), digits.allSatisfy(\.isASCII) else {
                return nil
            }
            fraction = Double(f) / pow(10, Double(digits.count))
        }
        return Double(minutes) * 60 + Double(seconds) + fraction
    }

    static func parseMetadata(_ body: Substring) -> (String, String)? {
        guard let colon = body.firstIndex(of: ":") else { return nil }
        let key = body[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty, key.allSatisfy({ $0.isLetter && $0.isASCII }) else { return nil }
        let value = body[body.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (key, value)
    }

    /// Removes enhanced word tags `<mm:ss.xx>` and trims spaces.
    static func clean(_ text: String) -> String {
        var out = ""
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "<") {
            out += rest[..<open]
            if let close = rest[open...].firstIndex(of: ">"),
               parseStamp(rest[rest.index(after: open)..<close]) != nil {
                rest = rest[rest.index(after: close)...]
            } else {
                out.append("<")
                rest = rest[rest.index(after: open)...]
            }
        }
        out += rest
        return out
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
