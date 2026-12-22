import AppKit
import LyricsCore

/// Wires reader → playback clock → state machine → lyrics service → overlay. Main thread.
///
/// What shows is decided by core's `OverlayStateMachine`; this class runs its side
/// effects (lookups, the one timer) and holds the settings. Published values change only when something
/// on screen changes, so nothing redraws while paused.
@MainActor
final class AppModel: ObservableObject {
    struct Display: Equatable {
        /// Changes with every new song or lyrics, so the reel snaps instead of rolling.
        let id: Int
        let songKey: SongKey
        let timeline: LyricsTimeline
        let duration: Double?
    }

    /// What the overlay shows.
    @Published private(set) var overlayState: OverlayState = .hidden
    /// Synced lyrics for `.lyrics`.
    @Published private(set) var display: Display?
    /// Plain lyrics for `.notTimed`.
    @Published private(set) var plainLines: [String] = [] { didSet { plainFirst = 0 } }
    /// The first plain line shown; the scroll wheel moves it while hovered.
    @Published private(set) var plainFirst = 0
    /// The size of the non-reel state view, for the mouse tracker (not published: no redraws).
    var contentSize: CGSize = .zero
    /// One line per status-menu phrase: "synced lyrics", "not timed", "no lyrics", or nil.
    @Published private(set) var lyricsKind: String?
    @Published private(set) var isPlaying = false
    @Published private(set) var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    @Published private(set) var maxPillWidth: CGFloat = 820
    /// The "+0.5 s" toast after a sync offset change, shown for 1.5 s.
    @Published private(set) var offsetToast: String?
    /// The sync offset of the current song, for the menu.
    @Published private(set) var currentOffset: Double = 0
    /// The strip's "Saved" label and value highlight after a press (timers in core's `SyncControl.Feedback`).
    @Published private(set) var syncSaved = false
    @Published private(set) var syncHighlighted = false

    @Published var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            settings.save(to: defaults)
            if settings.textSize != oldValue.textSize { updateMaxWidth() }
        }
    }

    // Shorthands used by the views and the overlay controller.
    var textSize: Double { settings.textSize }
    var glassOpacity: Double {
        get { settings.glassOpacity }
        set { settings.glassOpacity = newValue }
    }
    var isLocked: Bool {
        get { settings.isLocked }
        set { settings.isLocked = newValue }
    }
    var overlayEnabled: Bool {
        get { settings.showLyrics }
        set { settings.showLyrics = newValue }
    }

    // MARK: Hover state (set by the mouse tracker)

    /// Unlocked and the mouse is over the pill or the strip: 3-line pill + hover strip.
    @Published private(set) var isHovered = false
    /// Locked, the mouse is over the pill and Option is held: only the Unlock button shows.
    @Published private(set) var isOptionUnlocking = false
    /// When the hover changed, for the 250 ms grow/shrink.
    private(set) var hoverChangedAt: Double = -10
    /// True for the 250 ms after a hover change, so the pill redraws while paused.
    @Published private(set) var isHoverAnimating = false
    static let hoverDuration = 0.25

    /// Owned here (not `@State`), so the transition survives view updates.
    let reelAnimator = ReelAnimator()

    /// Called with true while the reader should poll fast (400 ms): something shows, or a lookup is
    /// pending (so the overlay appears within about 2 s).
    var onFastPollingChange: ((Bool) -> Void)?

    private let service: LyricsService
    private let offsets: OffsetStore
    private let defaults: UserDefaults
    private var clock = PlaybackClock()
    private var machine = OverlayStateMachine()
    private var lookupTask: Task<Void, Never>?
    /// Synced lyrics or plain lines for the machine's current song.
    private var lyrics: (key: SongKey, result: LyricsResult)?
    private var nextDisplayID = 0
    private var deadline: DispatchWorkItem?
    private var toastEnd: DispatchWorkItem?
    private var syncFeedback = SyncControl.Feedback()
    private var savedEnd: DispatchWorkItem?
    private var highlightEnd: DispatchWorkItem?
    private var hoverAnimationEnd: DispatchWorkItem?
    private var lastFast: Bool?
    private var observers: [NSObjectProtocol] = []

    init(service: LyricsService, offsets: OffsetStore, defaults: UserDefaults = .standard) {
        self.service = service
        self.offsets = offsets
        self.defaults = defaults
        settings = Settings.load(from: defaults)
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
        setIfChanged(\.maxPillWidth, PillMetrics.maxPillWidth(textSize: textSize, screenWidth: screen))
    }

    /// The pill's width now (for the mouse tracker's hit test). Small states are narrower; the
    /// tracker treats them as the full width, which only widens the hover area.
    func currentPillWidth(at now: Double) -> CGFloat {
        guard overlayState == .lyrics, let display else { return maxPillWidth }
        let index = display.timeline.index(at: position(at: now))
        return PillMetrics.width(lines: display.timeline.lines, current: index, textSize: textSize,
                                 maxWidth: maxPillWidth, design: settings.font.nsDesign)
    }

    func scrollPlain(by lines: Int) {
        let maxFirst = max(0, plainLines.count - NotTimedView.visibleLines)
        setIfChanged(\.plainFirst, min(max(0, plainFirst + lines), maxFirst))
    }

    func stepTextSize(_ direction: Double) {
        settings.textSize += direction * Settings.textSizeStep
    }

    // MARK: Hover

    func setHover(_ hovered: Bool, optionUnlocking: Bool) {
        if hovered != isHovered {
            let now = ProcessInfo.processInfo.systemUptime
            let current = hoverAmount(at: now) // reverse from wherever the animation is
            isHovered = hovered
            hoverChangedAt = now - Self.hoverDuration * (hovered ? current : 1 - current)
            isHoverAnimating = true
            hoverAnimationEnd?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.isHoverAnimating = false }
            hoverAnimationEnd = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.hoverDuration + 0.05, execute: work)
        }
        setIfChanged(\.isOptionUnlocking, optionUnlocking)
    }

    /// 0 = 2-line pill, 1 = 3-line hover pill, eased over 250 ms.
    func hoverAmount(at now: Double) -> Double {
        let t = min(1, max(0, (now - hoverChangedAt) / Self.hoverDuration))
        let eased = SoftRoll.eased(t)
        return isHovered ? eased : 1 - eased
    }

    // MARK: Sync offset

    /// ±0.5 s for the current song only, saved at once. From the menu a toast shows on the overlay for
    /// 1.5 s; from the strip its "Saved" label confirms instead.
    func adjustOffset(steps: Int, fromStrip: Bool = false) {
        guard let key = machine.currentSong?.key else { return }
        applyOffset(for: key, fromStrip: fromStrip) { try $0.adjust(by: steps, for: key.id) }
    }

    /// Back to 0.0 s for the current song (the strip's value button).
    func resetOffset() {
        guard let key = machine.currentSong?.key else { return }
        applyOffset(for: key, fromStrip: true) { try $0.set(0, for: key.id) }
    }

    private func applyOffset(for key: SongKey, fromStrip: Bool, _ change: (OffsetStore) throws -> Double) {
        guard let value = try? change(offsets) else {
            Log.shared.error("offset save failed")
            return
        }
        currentOffset = value
        if let display, display.songKey == key {
            var timeline = display.timeline
            timeline.offset = value
            self.display = Display(id: display.id, songKey: key, timeline: timeline, duration: display.duration)
        }
        if fromStrip {
            showSyncSaved(value)
        } else {
            offsetToast = Self.offsetText(value)
            toastEnd?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.offsetToast = nil }
            toastEnd = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
        }
    }

    private func showSyncSaved(_ value: Double) {
        let now = ProcessInfo.processInfo.systemUptime
        syncFeedback.press(at: now)
        setIfChanged(\.syncSaved, true)
        setIfChanged(\.syncHighlighted, true)
        savedEnd?.cancel()
        highlightEnd?.cancel()
        let saved = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.setIfChanged(\.syncSaved, self.syncFeedback.isSaved(at: ProcessInfo.processInfo.systemUptime))
        }
        let highlight = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.setIfChanged(\.syncHighlighted,
                              self.syncFeedback.isHighlighted(at: ProcessInfo.processInfo.systemUptime))
        }
        savedEnd = saved
        highlightEnd = highlight
        DispatchQueue.main.asyncAfter(deadline: .now() + SyncControl.Feedback.savedDuration + 0.01, execute: saved)
        DispatchQueue.main.asyncAfter(deadline: .now() + SyncControl.Feedback.highlightDuration + 0.01,
                                      execute: highlight)
        if let app = NSApp {
            NSAccessibility.post(element: app, notification: .announcementRequested,
                                 userInfo: [.announcement: SyncControl.announcement(value)])
        }
    }

    var hasSong: Bool { machine.currentSong != nil }

    var syncAvailability: SyncControl.Availability {
        SyncControl.availability(state: overlayState, hasSong: hasSong)
    }

    static func offsetText(_ seconds: Double) -> String {
        SyncControl.valueText(seconds)
    }

    // MARK: Reader input

    func handle(_ status: ReaderStatus) {
        let now = ProcessInfo.processInfo.systemUptime
        if case .ok(let snapshot) = status, !snapshot.title.isEmpty {
            clock.update(snapshot, at: now)
            setIfChanged(\.isPlaying, snapshot.isPlaying)
        } else if status != .transientError, status != .ad {
            clock.reset()
            setIfChanged(\.isPlaying, false)
        } else if status == .ad {
            setIfChanged(\.isPlaying, false)
        }
        let before = machine.currentSong?.key
        let commands = machine.reader(status, readyForLookup: clock.isReadyForLookup(at: now), at: now)
        if machine.currentSong?.key != before {
            lookupTask?.cancel()
            lyrics = nil
            lyricsKind = nil
            currentOffset = machine.currentSong.map { offsets.offset(for: $0.key.id) } ?? 0
        }
        run(commands)
        refresh(at: now)
    }

    private func run(_ commands: [OverlayStateMachine.Command]) {
        for case .lookup(let song) in commands {
            startLookup(song)
        }
    }

    // MARK: Lookup

    private func startLookup(_ song: Song) {
        let key = song.key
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
        guard key == machine.currentSong?.key else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let ms = Int(Date().timeIntervalSince(started) * 1000)
        switch result {
        case .synced(let lrc):
            lyrics = (key, result)
            Log.shared.info("lookup result: synced lines=\(LRCParser.parse(lrc).lines.count) ms=\(ms)")
        case .notTimed:
            lyrics = (key, result)
            Log.shared.info("lookup result: notTimed ms=\(ms)")
        case .instrumental:
            Log.shared.info("lookup result: instrumental ms=\(ms)")
        case .notFound:
            Log.shared.info("lookup result: notFound ms=\(ms)")
        case .serviceUnreachable:
            Log.shared.info("lookup result: serviceUnreachable ms=\(ms)")
        }
        switch result {
        case .synced: lyricsKind = "synced lyrics"
        case .notTimed: lyricsKind = "not timed"
        case .instrumental, .notFound: lyricsKind = "no lyrics"
        case .serviceUnreachable: lyricsKind = StatusMenu.unreachableKind
        }
        machine.lookupFinished(key: key, outcome: LookupOutcome(result), at: now)
        refresh(at: now)
    }

    // MARK: State

    /// Publishes the machine's state and the content for it, and arms the one timer.
    private func refresh(at now: Double) {
        let state = machine.state(at: now)
        switch state {
        case .lyrics:
            if let lyrics, case .synced(let lrc) = lyrics.result, display?.songKey != lyrics.key {
                nextDisplayID += 1
                display = Display(id: nextDisplayID, songKey: lyrics.key,
                                  timeline: LyricsTimeline(lrc: lrc, offset: offsets.offset(for: lyrics.key.id)),
                                  duration: clock.snapshot.flatMap { $0.duration > 0 ? $0.duration : nil })
            }
        case .notTimed:
            if let lyrics, case .notTimed(let text) = lyrics.result {
                setIfChanged(\.plainLines, NotTimedText.lines(text))
            }
        default:
            break
        }
        if state != .lyrics, display != nil, display?.songKey != machine.currentSong?.key {
            display = nil // a new song: drop the old lyrics at once
        }
        setIfChanged(\.overlayState, state)

        let fast = state.isVisible || (machine.currentSong != nil && lyrics == nil && isPlaying)
        if fast != lastFast {
            lastFast = fast
            onFastPollingChange?(fast) // only on change: the reader wakes on every call
        }

        deadline?.cancel()
        if let next = machine.nextDeadline(after: now) {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                let t = ProcessInfo.processInfo.systemUptime
                self.run(self.machine.tick(at: t))
                self.refresh(at: t)
            }
            deadline = work
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.01, next - now), execute: work)
        }
    }

    private func setIfChanged<T: Equatable>(_ path: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
        if self[keyPath: path] != value { self[keyPath: path] = value }
    }
}

/// Plain lyrics as display lines: trimmed, blank lines kept as stanza breaks but never doubled.
enum NotTimedText {
    static func lines(_ text: String) -> [String] {
        var out: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty, out.last?.isEmpty ?? true { continue }
            out.append(line)
        }
        while out.last?.isEmpty == true { out.removeLast() }
        return out
    }
}
