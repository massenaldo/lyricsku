import AppKit

/// The menu-bar item. T1: icon, version line and Quit only.
final class StatusMenu: NSObject {
    private let statusItem: NSStatusItem

    init(version: String) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.image = Self.threeBarsImage()
            button.toolTip = "LyricsKu"
        }

        let menu = NSMenu()
        let versionItem = NSMenuItem(title: "LyricsKu \(version)", action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        menu.addItem(versionItem)
        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: "Quit LyricsKu",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quit.keyEquivalentModifierMask = [.command]
        menu.addItem(quit)
        statusItem.menu = menu
    }

    /// Placeholder icon: three bars drawn as a template image, so it follows light/dark mode.
    static func threeBarsImage() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()
            let bars: [(y: CGFloat, width: CGFloat)] = [(12, 14), (8, 10), (4, 12)]
            for bar in bars {
                NSBezierPath(
                    roundedRect: NSRect(x: 2, y: bar.y, width: bar.width, height: 2),
                    xRadius: 1,
                    yRadius: 1
                ).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "LyricsKu"
        return image
    }
}
