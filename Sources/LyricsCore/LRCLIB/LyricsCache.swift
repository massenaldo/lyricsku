import Foundation

/// Disk cache of LRCLIB records (spec 4): `<dir>/<slug>-<fnv1a64>.json`, atomic writes, no pruning.
public struct LyricsCache: Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var record: LRCLIBRecord
        public var fetchedAt: Date
    }

    public let directory: URL

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LyricsKu/lrclib", isDirectory: true)
    }

    public init(directory: URL = LyricsCache.defaultDirectory) {
        self.directory = directory
    }

    public func fileURL(for key: SongKey) -> URL {
        directory.appendingPathComponent(key.cacheFileName, isDirectory: false)
    }

    /// Any age counts as a hit. A missing or unreadable file is a miss.
    public func load(_ key: SongKey) -> Entry? {
        guard let data = try? Data(contentsOf: fileURL(for: key)) else { return nil }
        return try? Self.decoder.decode(Entry.self, from: data)
    }

    public func store(_ record: LRCLIBRecord, for key: SongKey, fetchedAt: Date) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(Entry(record: record, fetchedAt: fetchedAt))
        try data.write(to: fileURL(for: key), options: .atomic)
    }

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()
}
