import AppKit
import LyricsCore
import SwiftUI

/// The menu-bar item: now playing and the status line; Show lyrics and Lock in place; the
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
            button.image = Self.menuBarImage()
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

    /// Logo C ("soft roll" note) as a template image, so it follows light/dark mode and the menu-bar tint.
    /// Drawn in the 64-unit grid of docs/brand/c-curve-menubar-template.svg, cropped to its content.
    static func menuBarImage() -> NSImage {
        let crop = NSRect(x: 2, y: 8, width: 60, height: 50)
        let height: CGFloat = 18
        let scale = height / crop.height
        let image = NSImage(size: NSSize(width: crop.width * scale, height: height), flipped: true) { _ in
            let transform = NSAffineTransform()
            transform.scale(by: scale)
            transform.translateX(by: -crop.minX, yBy: -crop.minY)
            transform.concat()

            func line(_ from: NSPoint, _ to: NSPoint, width: CGFloat, alpha: CGFloat) {
                let path = NSBezierPath()
                path.move(to: from)
                path.line(to: to)
                path.lineWidth = width
                path.lineCapStyle = .round
                NSColor.black.withAlphaComponent(alpha).setStroke()
                path.stroke()
            }

            let stem = NSBezierPath()
            stem.move(to: NSPoint(x: 17, y: 46))
            stem.curve(to: NSPoint(x: 41, y: 13), controlPoint1: NSPoint(x: 22.28, y: 13), controlPoint2: NSPoint(x: 25.64, y: 13))
            stem.line(to: NSPoint(x: 46, y: 13))
            stem.lineWidth = 6
            stem.lineCapStyle = .round
            NSColor.black.setStroke()
            stem.stroke()

            line(NSPoint(x: 53, y: 13), NSPoint(x: 57, y: 13), width: 6, alpha: 0.45)
            line(NSPoint(x: 33, y: 31), NSPoint(x: 57, y: 31), width: 5, alpha: 0.45)

            let head = NSBezierPath(ovalIn: NSRect(x: -9.5, y: -7.5, width: 19, height: 15))
            let place = AffineTransform(translationByX: 13, byY: 48)
            var tilt = AffineTransform(rotationByDegrees: -22)
            tilt.append(place)
            head.transform(using: tilt)
            NSColor.black.setFill()
            head.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "LyricsKu"
        return image
    }
}
