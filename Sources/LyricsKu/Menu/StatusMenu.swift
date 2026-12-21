import AppKit
import LyricsCore

/// The menu-bar item: now playing, the reader status line, Show lyrics, Lock in place, Move to default
/// position, version and Quit (spec 8; the other settings come in T7).
final class StatusMenu: NSObject {
    /// Set by the app delegate.
    var onToggleShown: (() -> Void)?
    var onToggleLocked: (() -> Void)?
    var onMoveToDefault: (() -> Void)?

    private let showItem = NSMenuItem(title: "Show lyrics", action: #selector(toggleShown), keyEquivalent: "")
    private let lockItem = NSMenuItem(title: "Lock in place (click-through)", action: #selector(toggleLocked),
                                      keyEquivalent: "")

    private let statusItem: NSStatusItem
    private let titleRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let artistRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let statusRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")

    init(version: String) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.image = Self.threeBarsImage()
            button.toolTip = "LyricsKu"
        }

        let menu = NSMenu()
        menu.autoenablesItems = false
        for row in [titleRow, artistRow, statusRow] {
            row.isEnabled = true // info rows: no action, but drawn in the normal text colour
            menu.addItem(row)
        }
        menu.addItem(.separator())
        for (item, shortcut) in [(showItem, HotKeys.showHide), (lockItem, HotKeys.lock)] {
            item.target = self
            item.keyEquivalent = shortcut.keyEquivalent
            item.keyEquivalentModifierMask = shortcut.cocoaModifiers
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let moveItem = NSMenuItem(title: "Move to default position", action: #selector(moveToDefault),
                                  keyEquivalent: "")
        moveItem.target = self
        menu.addItem(moveItem)
        menu.addItem(.separator())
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
        update(.chromeNotRunning)
    }

    func setShown(_ shown: Bool) {
        showItem.state = shown ? .on : .off
    }

    func setLocked(_ locked: Bool) {
        lockItem.state = locked ? .on : .off
    }

    @objc private func toggleShown() { onToggleShown?() }
    @objc private func toggleLocked() { onToggleLocked?() }
    @objc private func moveToDefault() { onMoveToDefault?() }

    /// Main thread. Shows the song (title bold, then artist) and the status line with a dot.
    func update(_ status: ReaderStatus) {
        let snapshot = status.snapshot.flatMap { $0.title.isEmpty ? nil : $0 }
        titleRow.isHidden = snapshot == nil
        artistRow.isHidden = snapshot?.artist.isEmpty ?? true
        if let snapshot {
            let bold = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
            titleRow.attributedTitle = NSAttributedString(string: snapshot.title, attributes: [.font: bold])
            artistRow.title = snapshot.artist
        }

        let connected: Bool
        switch status {
        case .ok, .ad: connected = true
        default: connected = false
        }
        let line = NSMutableAttributedString(
            string: "● ",
            attributes: [.foregroundColor: connected ? NSColor.systemGreen : NSColor.systemGray]
        )
        line.append(NSAttributedString(
            string: status.menuLine,
            attributes: [.font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
                         .foregroundColor: NSColor.secondaryLabelColor]
        ))
        statusRow.attributedTitle = line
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
