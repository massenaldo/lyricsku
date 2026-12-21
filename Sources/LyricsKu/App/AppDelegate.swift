import AppKit
import LyricsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenu: StatusMenu?
    private var reader: ChromeReader?

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? LyricsKuInfo.version
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.shared.info("launch version=\(Self.appVersion)")
        let menu = StatusMenu(version: Self.appVersion)
        statusMenu = menu

        guard let snippet = ChromeReader.loadSnippet() else {
            Log.shared.error("snippet.js missing from the app bundle")
            return
        }
        let reader = ChromeReader(snippet: snippet)
        reader.onUpdate = { [weak menu] status in menu?.update(status) }
        reader.start()
        self.reader = reader
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.shared.info("quit")
    }
}
