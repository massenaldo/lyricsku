import AppKit
import LyricsCore

/// Watches for a full-screen app on the pill's display (spec section 7, option B) and reports changes.
/// Checks on Space changes, app activation, and every 2 s while the pill is visible.
/// `CGWindowListCopyWindowInfo` is read for bounds, layer and owner PID only, which needs no permission.
@MainActor
final class FullScreenMover {
    /// Called on the main thread when the answer changes.
    var onChange: ((Bool) -> Void)?
    /// The pill's screen, in Cocoa coordinates.
    var screenFrame: () -> NSRect? = { nil }

    private(set) var isFullScreen = false
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                // Space switches animate; check now and once the animation has settled.
                MainActor.assumeIsolated { self?.check() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self?.check() }
            })
        }
    }

    /// Polls every 2 s only while the pill is visible.
    func setActive(_ active: Bool) {
        if active, timer == nil {
            let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            t.tolerance = 0.5
            RunLoop.main.add(t, forMode: .common)
            timer = t
            check()
        } else if !active {
            timer?.invalidate()
            timer = nil
        }
    }

    func check() {
        let now = detect()
        guard now != isFullScreen else { return }
        isFullScreen = now
        Log.shared.info("full screen=\(now)")
        onChange?(now)
    }

    private func detect() -> Bool {
        guard let frame = screenFrame(),
              let mainHeight = NSScreen.screens.first?.frame.height,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return false }
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let cgFrame = FullScreenDetector.coreGraphicsFrame(of: ScreenRect(frame), mainScreenHeight: mainHeight)
        return FullScreenDetector.isFullScreen(
            windows: FullScreenDetector.windows(fromWindowList: list),
            frontmostPID: pid,
            screenFrame: cgFrame
        )
    }
}
