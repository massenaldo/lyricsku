import Foundation

/// File log at ~/Library/Logs/LyricsKu/lyricsku.log, max 1 MB with one rotation (spec 10).
/// Never log lyric text. Song titles only in "lookup start/result" lines.
final class Log: @unchecked Sendable {
    static let shared = Log()

    static let maxBytes: UInt64 = 1_000_000

    private let queue = DispatchQueue(label: "lyricsku.log")
    private let fileURL: URL
    private let rotatedURL: URL
    private let formatter: ISO8601DateFormatter

    init(directory: URL? = nil) {
        let dir = directory ?? FileManager.default
            .urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/LyricsKu", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("lyricsku.log")
        rotatedURL = dir.appendingPathComponent("lyricsku.log.1")
        formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func info(_ message: String) { write("INFO", message) }
    func error(_ message: String) { write("ERROR", message) }

    private func write(_ level: String, _ message: String) {
        let stamp = Date()
        queue.async { [self] in
            let line = "\(formatter.string(from: stamp)) \(level) \(message)\n"
            guard let data = line.data(using: .utf8) else { return }
            rotateIfNeeded(adding: UInt64(data.count))
            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }

    private func rotateIfNeeded(adding count: UInt64) {
        let fm = FileManager.default
        let size = (try? fm.attributesOfItem(atPath: fileURL.path)[.size] as? UInt64) ?? 0
        guard size + count > Self.maxBytes else { return }
        try? fm.removeItem(at: rotatedURL)
        try? fm.moveItem(at: fileURL, to: rotatedURL)
    }
}
