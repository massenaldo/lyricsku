import Foundation

/// Per-song sync offsets (spec 8): a JSON dictionary of song key to seconds,
/// in `~/Library/Application Support/LyricsKu/offsets.json`, written atomically.
public final class OffsetStore: @unchecked Sendable {
    public static let step = 0.5
    public static let limit = 10.0

    private let fileURL: URL
    private let lock = NSLock()
    private var offsets: [String: Double]

    public static var defaultFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LyricsKu/offsets.json")
    }

    /// Loads the file if it exists. A missing or unreadable file starts empty.
    public init(fileURL: URL = OffsetStore.defaultFileURL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([String: Double].self, from: data) {
            offsets = decoded.mapValues(Self.normalised)
        } else {
            offsets = [:]
        }
    }

    /// Rounds to the 0.5 s grid and clamps to ±10 s.
    public static func normalised(_ seconds: Double) -> Double {
        guard seconds.isFinite else { return 0 }
        let stepped = (seconds / step).rounded() * step
        return min(limit, max(-limit, stepped)) + 0 // + 0 turns -0.0 into 0.0
    }

    public func offset(for songKey: String) -> Double {
        lock.withLock { offsets[songKey] ?? 0 }
    }

    /// Sets the offset (normalised) and saves. Returns the stored value.
    @discardableResult
    public func set(_ seconds: Double, for songKey: String) throws -> Double {
        let value = Self.normalised(seconds)
        let snapshot: [String: Double] = lock.withLock {
            if value == 0 {
                offsets.removeValue(forKey: songKey)
            } else {
                offsets[songKey] = value
            }
            return offsets
        }
        try save(snapshot)
        return value
    }

    /// Moves the offset by `steps` × 0.5 s (e.g. +1 or -1) and saves. Returns the new value.
    @discardableResult
    public func adjust(by steps: Int, for songKey: String) throws -> Double {
        try set(offset(for: songKey) + Double(steps) * Self.step, for: songKey)
    }

    private func save(_ snapshot: [String: Double]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        try encoder.encode(snapshot).write(to: fileURL, options: .atomic)
    }
}
