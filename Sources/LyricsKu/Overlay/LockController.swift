import AppKit

/// Hover, lock and Option-to-unlock, by polling at 10 Hz while the pill is visible (spec section 7).
///
/// `NSEvent.mouseLocation`, `NSEvent.modifierFlags` and `NSEvent.pressedMouseButtons` are class
/// properties that need no Accessibility or Input Monitoring permission. There are no global event
/// monitors anywhere in the app.
///
/// The panel ignores the mouse except while the pointer is over the pill (or the strip), so the panel's
/// empty margins never block clicks on the page underneath.
@MainActor
final class LockController {
    struct Areas {
        /// The pill, in screen coordinates.
        var pill: NSRect
        /// The hover strip or the Unlock button above the pill, in screen coordinates.
        var chrome: NSRect
    }

    /// Small slack around the pill, so the edge does not flicker.
    static let slack: CGFloat = 4

    private let panel: NSPanel
    private let model: AppModel
    /// Supplied by the overlay controller: where the pill and its chrome are now.
    var areas: () -> Areas? = { nil }
    /// True while the pill or the grip is being dragged: stay hovered even if the pointer runs ahead.
    var isDragging = false

    private var timer: Timer?

    init(panel: NSPanel, model: AppModel) {
        self.panel = panel
        self.model = model
    }

    func setActive(_ active: Bool) {
        if active, timer == nil {
            let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
            t.tolerance = 0.02
            RunLoop.main.add(t, forMode: .common)
            timer = t
            tick()
        } else if !active {
            timer?.invalidate()
            timer = nil
            model.setHover(false, optionUnlocking: false)
            panel.ignoresMouseEvents = true
        }
    }

    func tick() {
        let mouse = NSEvent.mouseLocation
        let buttonDown = NSEvent.pressedMouseButtons != 0
        guard let areas = areas() else { return }
        let overPill = areas.pill.insetBy(dx: -Self.slack, dy: -Self.slack).contains(mouse)
        let overChrome = areas.chrome.insetBy(dx: -Self.slack, dy: -Self.slack).contains(mouse)

        let hovered: Bool
        let optionUnlocking: Bool
        if model.isLocked {
            hovered = false
            let option = NSEvent.modifierFlags.contains(.option)
            // Once Unlock shows, moving up to it keeps it shown.
            let over = overPill || (model.isOptionUnlocking && overChrome)
            optionUnlocking = option && over
        } else {
            optionUnlocking = false
            // While hovered, the strip counts too; a held button (slider, drag) keeps the hover.
            hovered = isDragging || overPill || (model.isHovered && (overChrome || buttonDown))
        }
        model.setHover(hovered, optionUnlocking: optionUnlocking)

        let acceptsMouse = hovered || optionUnlocking
        if panel.ignoresMouseEvents == acceptsMouse {
            panel.ignoresMouseEvents = !acceptsMouse
        }
    }
}
