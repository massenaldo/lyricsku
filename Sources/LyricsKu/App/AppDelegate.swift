import AppKit
import Combine
import LyricsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenu: StatusMenu?
    private var reader: ChromeReader?
    private var model: AppModel?
    private var panel: OverlayPanel?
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

        let panel = OverlayPanel(model: model)
        panel.placeAtDefaultSpot(
            maxPillWidth: model.maxPillWidth,
            pillHeight: ReelLayout.pillHeight(hoverAmount: 0, size: model.textSize)
        )
        self.panel = panel
        model.$display
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak panel] visible in visible ? panel?.show() : panel?.hide() }
            .store(in: &cancellables)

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
