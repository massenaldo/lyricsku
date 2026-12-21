import AppKit
import LyricsCore

/// Polls the YouTube Music tab in Chrome over Apple Events (spec 3).
///
/// All Apple Events go through one dedicated serial `Thread`. No event is ever sent while Chrome is not
/// running: the loop checks `runningApplications` right before each scan and read, and while Chrome is
/// closed it sleeps until the launch notification wakes it. Text from the page never goes into a script:
/// only the integer window and tab ids are formatted into the source.
final class ChromeReader: @unchecked Sendable {
    static let chromeBundleID = "com.google.Chrome"
    static let fastInterval: TimeInterval = 0.4
    static let slowInterval: TimeInterval = 2
    static let scanInterval: TimeInterval = 3

    /// Called on the main thread with every new status.
    var onUpdate: ((ReaderStatus) -> Void)?

    private let snippetLiteral: String
    private let lock = NSLock()
    private var chromeRunningFlag = false
    private var overlayShownFlag = true
    private let wake = DispatchSemaphore(value: 0)
    private var thread: Thread?
    private var observers: [NSObjectProtocol] = []

    // Reader-thread state only.
    private let transport: AppleEventTransport = NSAppleScriptTransport()
    private var picker = TabPicker()
    private var hold = TransientHold()
    private var clock = PlaybackClock()
    private var tabs: [TabRef] = []
    private var lastScan: TimeInterval = -.infinity
    private var lastStatus: ReaderStatus?
    private var roundTrips: [Double] = []
    private var lastTimingLog: TimeInterval = 0

    init(snippet: String) {
        snippetLiteral = Self.appleScriptLiteral(snippet)
    }

    /// Main thread.
    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.bundleIdentifier == Self.chromeBundleID else { return }
                self?.refreshChromeRunning()
            })
        }
        refreshChromeRunning()

        let thread = Thread { [weak self] in self?.loop() }
        thread.name = "LyricsKu.ChromeReader"
        thread.qualityOfService = .userInitiated
        self.thread = thread
        thread.start()
    }

    /// Main thread. Polls every 400 ms while shown, every 2 s while hidden.
    func setOverlayShown(_ shown: Bool) {
        lock.withLock { overlayShownFlag = shown }
        wake.signal()
    }

    private func refreshChromeRunning() {
        let running = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == Self.chromeBundleID && !$0.isTerminated
        }
        lock.withLock { chromeRunningFlag = running }
        Log.shared.info("chrome running=\(running)")
        wake.signal()
    }

    // MARK: Reader thread

    private func loop() {
        while true {
            let wait = autoreleasepool { tick() }
            _ = wake.wait(timeout: .now() + wait)
        }
    }

    private func isChromeRunning() -> Bool {
        guard lock.withLock({ chromeRunningFlag }) else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: Self.chromeBundleID)
            .contains { !$0.isTerminated }
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// One poll. Returns how long to wait before the next one.
    private func tick() -> TimeInterval {
        guard isChromeRunning() else {
            picker = TabPicker()
            clock.reset()
            tabs = []
            lastScan = -.infinity
            publish(.chromeNotRunning)
            return 3600 // the launch notification wakes us
        }

        switch AutomationPermission.check(bundleID: Self.chromeBundleID) {
        case .denied:
            publish(.automationDenied)
            return Self.slowInterval
        case .targetNotRunning:
            publish(.chromeNotRunning)
            return Self.slowInterval
        case .allowed, .notDetermined, .unknown:
            break // .notDetermined: the first real call shows the prompt once
        }

        if picker.target == nil || now - lastScan >= Self.scanInterval {
            if let status = scanTabs() {
                publish(status)
                return Self.slowInterval
            }
        }
        guard let target = picker.target else {
            publish(.noMusicTab)
            return Self.slowInterval
        }
        guard isChromeRunning() else { return 0 }

        let status = readTab(target)
        if status == .transientError {
            picker.targetVanished()
            lastScan = -.infinity // rescan at once
        }
        publish(status)
        logTimingsIfDue()

        switch status {
        case .ok, .ad:
            return lock.withLock { overlayShownFlag } ? Self.fastInterval : Self.slowInterval
        case .transientError:
            return Self.fastInterval
        default:
            return Self.slowInterval
        }
    }

    /// Lists music tabs and updates the picker. Returns a status only when the scan itself failed or
    /// found nothing.
    private func scanTabs() -> ReaderStatus? {
        lastScan = now
        do {
            tabs = Self.parseTabList(try transport.run(Self.listTabsSource))
        } catch let error as AppleScriptError {
            return ChromeErrorClassifier.classify(number: error.number, message: error.message)
        } catch {
            return .transientError
        }
        guard !tabs.isEmpty else {
            picker.update(tabs: [], playing: [:], now: now)
            return .noMusicTab
        }
        var playing: [TabRef: Bool] = [:]
        if tabs.count > 1 {
            for tab in tabs {
                guard isChromeRunning() else { return .chromeNotRunning }
                if case .ok(let s) = readTab(tab) { playing[tab] = s.isPlaying }
            }
        }
        picker.update(tabs: tabs, playing: playing, now: now)
        return nil
    }

    private func readTab(_ tab: TabRef) -> ReaderStatus {
        let started = now
        let result: NSAppleEventDescriptor
        do {
            result = try transport.run(readTabSource(tab))
        } catch let error as AppleScriptError {
            return ChromeErrorClassifier.classify(number: error.number, message: error.message)
        } catch {
            return .transientError
        }
        roundTrips.append((now - started) * 1000)

        switch PlayerSnapshot.parse(json: result.stringValue ?? "") {
        case .snapshot(let s) where s.isAd:
            return .ad
        case .snapshot(let s):
            if tab == picker.target {
                let events = clock.update(s, at: now)
                if events.songChanged { Log.shared.info("song change") }
                if events.seeked { Log.shared.info("seek") }
            }
            return .ok(s)
        case .pageError, .invalid:
            return .transientError
        }
    }

    private func publish(_ raw: ReaderStatus) {
        let status = hold.filter(raw, now: now)
        if Self.kind(status) != lastStatus.map(Self.kind) {
            Log.shared.info("reader status=\(Self.kind(status))")
        }
        lastStatus = status
        DispatchQueue.main.async { [weak self] in self?.onUpdate?(status) }
    }

    private func logTimingsIfDue() {
        guard now - lastTimingLog >= 60, !roundTrips.isEmpty else { return }
        let sorted = roundTrips.sorted()
        let p50 = sorted[sorted.count / 2]
        let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
        Log.shared.info(String(format: "roundtrip p50=%.1fms p95=%.1fms n=%d", p50, p95, sorted.count))
        roundTrips.removeAll(keepingCapacity: true)
        lastTimingLog = now
    }

    // MARK: Scripts

    static let listTabsSource = """
    with timeout of 2 seconds
        tell application id "com.google.Chrome"
            set found to {}
            repeat with w in windows
                set wid to id of w
                repeat with t in tabs of w
                    if (URL of t) starts with "https://music.youtube.com/" then
                        set end of found to {wid, id of t}
                    end if
                end repeat
            end repeat
            return found
        end tell
    end timeout
    """

    /// Only the integer ids are formatted in. The snippet is our own constant text.
    private func readTabSource(_ tab: TabRef) -> String {
        """
        with timeout of 2 seconds
            tell application id "com.google.Chrome"
                return execute (tab id \(tab.tabID) of window id \(tab.windowID)) javascript \(snippetLiteral)
            end tell
        end timeout
        """
    }

    static func parseTabList(_ list: NSAppleEventDescriptor) -> [TabRef] {
        guard list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).compactMap { i in
            guard let item = list.atIndex(i), item.numberOfItems >= 2,
                  let w = item.atIndex(1), let t = item.atIndex(2) else { return nil }
            return TabRef(windowID: Int(w.int32Value), tabID: Int(t.int32Value))
        }
    }

    /// Quotes our snippet as an AppleScript string literal.
    static func appleScriptLiteral(_ text: String) -> String {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    /// Status kind for logs: never includes song titles or lyrics.
    static func kind(_ s: ReaderStatus) -> String {
        switch s {
        case .chromeNotRunning: "chromeNotRunning"
        case .automationDenied: "automationDenied"
        case .javascriptOff: "javascriptOff"
        case .noMusicTab: "noMusicTab"
        case .transientError: "transientError"
        case .ad: "ad"
        case .ok(let snap): snap.isReady ? (snap.isPlaying ? "playing" : "paused") : "loading"
        }
    }

    /// Loads snippet.js: from the .app's Resources, or from the SwiftPM bundle under `swift run`.
    static func loadSnippet() -> String? {
        if let url = Bundle.main.url(forResource: "snippet", withExtension: "js"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        let resourceBundle = Bundle.main.bundleURL.appendingPathComponent("LyricsKu_LyricsKu.bundle")
        if let bundle = Bundle(url: resourceBundle),
           let url = bundle.url(forResource: "snippet", withExtension: "js") {
            return try? String(contentsOf: url, encoding: .utf8)
        }
        return nil
    }
}
