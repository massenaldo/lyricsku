import AppKit
import LyricsCore
import SwiftUI

/// The menu-bar item (spec 8): now playing and the status line; Show lyrics and Lock in place; the
/// settings rows; the sync offset; Open Automation settings… (only while denied); Move to default
/// position; Quit.
final class StatusMenu: NSObject {
    static let automationSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!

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
    private let rowsItem = NSMenuItem()
    private let rowsSeparator = NSMenuItem.separator()
    private let automationItem = NSMenuItem(title: "Open Automation settings…", action: #selector(openAutomation),
                                            keyEquivalent: "")
    private var lastStatus: ReaderStatus = .chromeNotRunning
    private var lyricsKind: String?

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
        rowsItem.isHidden = true // until `attach(model:)`
        rowsSeparator.isHidden = true
        menu.addItem(rowsItem)
        menu.addItem(rowsSeparator)
        automationItem.target = self
        automationItem.isHidden = true
        menu.addItem(automationItem)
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
    @objc private func openAutomation() { NSWorkspace.shared.open(Self.automationSettingsURL) }

    /// Adds the settings rows, live-bound to the model.
    @MainActor
    func attach(model: AppModel) {
        let hosting = NSHostingView(rootView: MenuRows(model: model))
        hosting.frame = NSRect(origin: .zero, size: hosting.fittingSize)
        hosting.autoresizingMask = [.width, .height]
        rowsItem.view = hosting
        rowsItem.isHidden = false
        rowsSeparator.isHidden = false
    }

    /// "synced lyrics" / "not timed" / "no lyrics" for the connected status line.
    func setLyricsKind(_ kind: String?) {
        lyricsKind = kind
        update(lastStatus)
    }

    /// Main thread. Shows the song (title bold, then artist) and the status line with a dot.
    func update(_ status: ReaderStatus) {
        lastStatus = status
        automationItem.isHidden = status != .automationDenied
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
            string: Self.line(for: status, lyricsKind: lyricsKind),
            attributes: [.font: NSFont.menuFont(ofSize: NSFont.smallSystemFontSize),
                         .foregroundColor: NSColor.secondaryLabelColor]
        ))
        statusRow.attributedTitle = line
    }

    /// Spec 5 copy: "Chrome connected · synced lyrics" / "· not timed" / "· no lyrics", else the reader's line.
    static let unreachableKind = "unreachable"

    static func line(for status: ReaderStatus, lyricsKind: String?) -> String {
        if case .ok = status, lyricsKind == unreachableKind { return "Can't reach lyrics service" }
        if case .ok(let s) = status, s.isReady, let lyricsKind { return "Chrome connected · \(lyricsKind)" }
        return status.menuLine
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
