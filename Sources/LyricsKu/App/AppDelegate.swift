import AppKit
import Combine
import LyricsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenu: StatusMenu?
    private var reader: ChromeReader?
    private var model: AppModel?
    private var overlay: OverlayController?
    private var hotKeys: HotKeys?
    private var cancellables: Set<AnyCancellable> = []

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? LyricsKuInfo.version
    }

    @MainActor
    func applicationDidFinishLaunching(_ notification: Notification) {
        // `--snapshot <dir>`: render the design frames and quit (CI).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot") {
            let dir = i + 1 < args.count ? args[i + 1] : "snapshots"
            exit(SnapshotRenderer.run(outputDirectory: dir))
        }

        Log.shared.info("launch version=\(Self.appVersion)")
        let menu = StatusMenu(version: Self.appVersion)
        statusMenu = menu

        let service = LyricsService(
            client: LRCLIBClient(userAgent: LyricsKuInfo.userAgent(version: Self.appVersion)),
            cache: LyricsCache()
        )
        let model = AppModel(service: service, offsets: OffsetStore())
        self.model = model

        let overlay = OverlayController(model: model)
        self.overlay = overlay

        // Menu items and global shortcuts (Carbon, no permission needed).
        menu.onToggleShown = { [weak overlay] in overlay?.toggleShown() }
        menu.onToggleLocked = { [weak overlay] in overlay?.toggleLocked() }
        menu.onMoveToDefault = { [weak overlay] in overlay?.moveToDefaultPosition() }
        menu.attach(model: model)
        model.$settings.map(\.showLyrics).removeDuplicates()
            .sink { [weak menu] in menu?.setShown($0) }.store(in: &cancellables)
        model.$settings.map(\.isLocked).removeDuplicates()
            .sink { [weak menu] in menu?.setLocked($0) }.store(in: &cancellables)
        model.$lyricsKind.removeDuplicates()
            .sink { [weak menu] in menu?.setLyricsKind($0) }.store(in: &cancellables)
        let hotKeys = HotKeys()
        hotKeys.register(HotKeys.showHide) { [weak overlay] in overlay?.toggleShown() }
        hotKeys.register(HotKeys.lock) { [weak overlay] in overlay?.toggleLocked() }
        self.hotKeys = hotKeys

        guard let snippet = ChromeReader.loadSnippet() else {
            Log.shared.error("snippet.js missing from the app bundle")
            return
        }
        let reader = ChromeReader(snippet: snippet)
        reader.onUpdate = { [weak menu, weak model] status in
            menu?.update(status)
            MainActor.assumeIsolated { model?.handle(status) }
        }
        model.onFastPollingChange = { [weak reader] fast in reader?.setOverlayShown(fast) }
        reader.start()
        self.reader = reader
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.shared.info("quit")
    }
}
