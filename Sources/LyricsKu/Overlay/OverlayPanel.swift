import AppKit
import SwiftUI

/// The floating, non-activating panel that holds the pill (spec section 7).
/// It never becomes key or main, so it never takes focus from Chrome.
final class OverlayPanel: NSPanel {
    /// Room around the pill for its shadow.
    static let margin: CGFloat = 32
    /// Pill bottom above the bottom of the visible frame (above the Dock).
    static let defaultBottomOffset: CGFloat = 132

    init(model: AppModel) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isFloatingPanel = true
        hidesOnDeactivate = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false // the pill draws its own shadow
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        // T5 has no hover, drag or lock yet: clicks go through to the app below. T6 adds the hover strip.
        ignoresMouseEvents = true

        let root = PanelRoot(model: model)
        let hosting = NSHostingView(rootView: root)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        contentView = hosting
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Sizes the panel for the widest pill and places it so the pill's bottom-centre anchor sits at the
    /// default spot on the main screen.
    func placeAtDefaultSpot(maxPillWidth: CGFloat, pillHeight: CGFloat) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let size = NSSize(width: maxPillWidth + Self.margin * 2, height: pillHeight + Self.margin * 2)
        let anchor = NSPoint(x: visible.midX, y: visible.minY + Self.defaultBottomOffset)
        let origin = NSPoint(x: anchor.x - size.width / 2, y: anchor.y - Self.margin)
        setFrame(NSRect(origin: origin, size: size), display: true)
    }

    func show() {
        guard !isVisible else { return }
        orderFrontRegardless()
    }

    func hide() {
        guard isVisible else { return }
        orderOut(nil)
    }
}

/// Puts the pill at the bottom centre of the panel (its anchor), with room for the shadow.
private struct PanelRoot: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            PillView(model: model)
        }
        .padding(OverlayPanel.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
