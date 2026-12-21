import Foundation

/// A Chrome tab, by the integer ids Chrome gives us (never page text).
public struct TabRef: Hashable, Sendable {
    public var windowID: Int
    public var tabID: Int

    public init(windowID: Int, tabID: Int) {
        self.windowID = windowID
        self.tabID = tabID
    }
}

/// Picks which YouTube Music tab to poll (spec 3.1 step 5). Pure; time is passed in.
public struct TabPicker: Sendable {
    public private(set) var target: TabRef?
    /// When each tab's current playing streak started (monotonic seconds).
    private var playingSince: [TabRef: Double] = [:]

    public init() {}

    /// Call at each tab scan.
    /// - Parameters:
    ///   - tabs: the music tabs found, in Chrome's order.
    ///   - playing: whether each tab is playing, from reading it at this scan (missing = unknown).
    ///   - now: monotonic seconds.
    @discardableResult
    public mutating func update(tabs: [TabRef], playing: [TabRef: Bool], now: Double) -> TabRef? {
        let present = Set(tabs)
        playingSince = playingSince.filter { present.contains($0.key) }
        for tab in tabs {
            if playing[tab] == true {
                if playingSince[tab] == nil { playingSince[tab] = now }
            } else if playing[tab] == false {
                playingSince[tab] = nil
            }
        }

        if tabs.count <= 1 {
            target = tabs.first
            return target
        }
        let nowPlaying = tabs.filter { playing[$0] == true }
        if let newest = nowPlaying.max(by: { (playingSince[$0] ?? 0) < (playingSince[$1] ?? 0) }) {
            target = newest
        } else if let current = target, present.contains(current) {
            // None playing: keep the last target.
        } else {
            target = tabs.first
        }
        return target
    }

    /// The current target failed or closed: forget it until the next scan.
    public mutating func targetVanished() {
        if let t = target { playingSince[t] = nil }
        target = nil
    }
}
