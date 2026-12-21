import AppKit
import LyricsCore

/// Wires reader → playback clock → lyrics service → pill. Main thread.
///
/// T5 scope: the pill shows only synced lyrics for the playing (or paused) song. Every other case
/// hides it. Published values change only when something on screen changes, so nothing redraws while
/// paused.
@MainActor
final class AppModel: ObservableObject {
    struct Display: Equatable {
        /// Changes with every new song or lyrics, so the reel snaps instead of rolling.
        let id: Int
        let songKey: SongKey
        let timeline: LyricsTimeline
        let duration: Double?
    }

    /// A song key must stay the same this long before we look it up. The page briefly reports
    /// mixed metadata while it switches tracks (seen on the owner's Mac in T4).
    static let keySettleTime = 0.6

    @Published private(set) var display: Display?
    @Published private(set) var isPlaying = false
    @Published private(set) var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    /// Bumped when the position jumps while paused, so the frozen pill redraws once.
    @Published private(set) var pausedRevision = 0
    @Published var textSize: Double = 30
    @Published var glassOpacity: Double = 0.78
    @Published private(set) var maxPillWidth: CGFloat = 820

    /// Owned here (not `@State`), so the transition survives view updates.
    let reelAnimator = ReelAnimator()

    /// Called with true while the reader should poll fast (400 ms): the pill is shown, or a song is
    /// playing and its lyrics are not settled yet (so the pill appears within about 2 s).
    var onFastPollingChange: ((Bool) -> Void)?

    private let service: LyricsService
    private let offsets: OffsetStore
    private var clock = PlaybackClock()
    private var candidateKey: SongKey?
    private var candidateSince: Double = 0
    private var lookupKey: SongKey?
    private var lookupTask: Task<Void, Never>?
    private var retryAt: Date?
    private var lyricsForKey: (key: SongKey, timeline: LyricsTimeline)?
    private var nextDisplayID = 0
    private var readerAllowsShowing = false
    private var observers: [NSObjectProtocol] = []

    init(service: LyricsService, offsets: OffsetStore) {
        self.service = service
        self.offsets = offsets
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }
        })
        updateMaxWidth()
    }

    func position(at now: Double) -> Double {
        clock.position(at: now)
    }

    func updateMaxWidth() {
        let screen = NSScreen.main?.visibleFrame.width ?? 1440
        maxPillWidth = PillMetrics.maxPillWidth(textSize: textSize, screenWidth: screen)
    }

    // MARK: Reader input

    func handle(_ status: ReaderStatus) {
        let now = ProcessInfo.processInfo.systemUptime
        guard case .ok(let snapshot) = status, !snapshot.title.isEmpty else {
            if status != .transientError { clearSong(hideOnly: status == .ad) }
            return
        }

        let wasPosition = clock.position(at: now)
        let events = clock.update(snapshot, at: now)
        setIfChanged(\.isPlaying, snapshot.isPlaying)
        if !snapshot.isPlaying, abs(clock.position(at: now) - wasPosition) > 0.05 || events.seeked {
            pausedRevision &+= 1
        }

        let key = snapshot.song.key
        if key != candidateKey {
            candidateKey = key
            candidateSince = now
        }
        if lyricsForKey?.key != key, display != nil {
            display = nil // a new song: hide the old lyrics at once
        }

        let settled = now - candidateSince >= Self.keySettleTime
        if settled, clock.isReadyForLookup(at: now) {
            if lookupKey != key {
                startLookup(snapshot.song)
            } else if let retryAt, Date() >= retryAt {
                startLookup(snapshot.song)
            }
        }
        readerAllowsShowing = true
        refreshVisibility()
    }

    private func clearSong(hideOnly: Bool) {
        readerAllowsShowing = false
        if !hideOnly {
            clock.reset()
            candidateKey = nil
            lookupKey = nil
            lookupDoneKey = nil
            lookupTask?.cancel()
            lyricsForKey = nil
            retryAt = nil
            setIfChanged(\.isPlaying, false)
        }
        refreshVisibility()
    }

    // MARK: Lookup

    private func startLookup(_ song: Song) {
        let key = song.key
        lookupKey = key
        retryAt = nil
        lookupTask?.cancel()
        Log.shared.info("lookup start: \(song.artist) - \(song.title)")
        let started = Date()
        lookupTask = Task { [weak self, service] in
            let result = await service.lookup(song)
            guard !Task.isCancelled else { return }
            self?.finishLookup(key: key, result: result, started: started)
        }
    }

    private func finishLookup(key: SongKey, result: LyricsResult, started: Date) {
        guard key == lookupKey else { return }
        lookupDoneKey = key
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        switch result {
        case .synced(let lrc):
            let timeline = LyricsTimeline(lrc: lrc, offset: offsets.offset(for: key.id))
            lyricsForKey = (key, timeline)
            Log.shared.info("lookup result: synced lines=\(timeline.lines.count) ms=\(ms)")
        case .notTimed:
            lyricsForKey = nil
            Log.shared.info("lookup result: notTimed ms=\(ms)")
        case .instrumental:
            lyricsForKey = nil
            Log.shared.info("lookup result: instrumental ms=\(ms)")
        case .notFound:
            lyricsForKey = nil
            Log.shared.info("lookup result: notFound ms=\(ms)")
        case .serviceUnreachable(let at):
            lyricsForKey = nil
            retryAt = at
            Log.shared.info("lookup result: serviceUnreachable ms=\(ms)")
        }
        refreshVisibility()
    }

    // MARK: Visibility

    private func refreshVisibility() {
        let wanted: (key: SongKey, timeline: LyricsTimeline)? =
            readerAllowsShowing && lyricsForKey?.key == candidateKey ? lyricsForKey : nil
        if let wanted {
            if display?.songKey != wanted.key || display?.timeline != wanted.timeline {
                nextDisplayID += 1
                display = Display(id: nextDisplayID, songKey: wanted.key, timeline: wanted.timeline,
                                  duration: clock.snapshot.flatMap { $0.duration > 0 ? $0.duration : nil })
            }
        } else if display != nil {
            display = nil
        }
        let fast = display != nil || (readerAllowsShowing && lookupDoneKey != candidateKey)
        if fast != lastFast {
            lastFast = fast
            onFastPollingChange?(fast) // only on change: the reader wakes on every call
        }
    }

    private var lastFast: Bool?
    private var lookupDoneKey: SongKey?

    private func setIfChanged<T: Equatable>(_ path: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}
