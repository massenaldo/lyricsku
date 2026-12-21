import AppKit
import LyricsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusMenu: StatusMenu?

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? LyricsKuInfo.version
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Log.shared.info("launch version=\(Self.appVersion)")
        statusMenu = StatusMenu(version: Self.appVersion)
    }

    func applicationWillTerminate(_ notification: Notification) {
        Log.shared.info("quit")
    }
}
