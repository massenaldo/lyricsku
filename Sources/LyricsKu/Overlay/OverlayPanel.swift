import AppKit
import Combine
import LyricsCore
import SwiftUI

/// The floating, non-activating panel that holds the pill.
/// It never becomes key or main, so it never takes focus from Chrome.
final class OverlayPanel: NSPanel {
    /// Room left, right and below the pill: its shadow, and the locked hint under it.
    static let margin: CGFloat = 32
    /// Room above the hover strip for its shadow.
    static let topMargin: CGFloat = 16
    /// The narrowest pill area, so the hover strip (about 500 pt) and its shadow always fit.
    static let minWidth: CGFloat = 540
    /// The strip area above the pill.
    static let chromeArea: CGFloat = HoverStrip.gap + HoverStrip.height

    init() {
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
        // Click-through until the pointer is over the pill (LockController decides).
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// The panel frame for a pill whose bottom-centre anchor is `anchor`. Sized for the widest pill and
    /// the 3-line hover height at the current text size, so it only resizes when the text size changes.
    static func frame(anchor: NSPoint, maxPillWidth: CGFloat, textSize: Double) -> NSRect {
        let pillHeight = ReelLayout.pillHeight(hoverAmount: 1, size: textSize)
        let width = max(maxPillWidth, minWidth) + margin * 2
        let height = margin + pillHeight + chromeArea + topMargin
        return NSRect(x: (anchor.x - width / 2).rounded(), y: (anchor.y - margin).rounded(),
                      width: width.rounded(), height: height.rounded())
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

/// Owns the panel and everything about where it is: saved position, drag, lock, full-screen lift.
@MainActor
final class OverlayController {
    let panel = OverlayPanel()
    private let model: AppModel
    private let store = PositionStore()
    private var position: OverlayPosition
    private let lock: LockController
    private let mover = FullScreenMover()
    private var cancellables: Set<AnyCancellable> = []
    private var observers: [NSObjectProtocol] = []
    /// The anchor shown now (bottom-centre of the pill), in screen coordinates.
    private(set) var anchor = NSPoint.zero
    private var drag: (mouse: NSPoint, anchor: NSPoint)?
    /// The hover strip's measured width (it depends on the system font), for the hit area.
    private var stripWidth: CGFloat = 520

    init(model: AppModel) {
        self.model = model
        position = OverlayPosition(saved: store.load())
        lock = LockController(panel: panel, model: model)

        let hosting = NSHostingView(rootView: PanelRoot(model: model, actions: actions))
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        panel.contentView = hosting

        lock.areas = { [weak self] in self?.areas() }
        mover.screenFrame = { [weak self] in self?.restingScreen().frame }
        mover.onChange = { [weak self] _ in self?.layout(animated: true) }

        Publishers.CombineLatest(model.$overlayState.map(\.isVisible).removeDuplicates(),
                                 model.$settings.map(\.showLyrics).removeDuplicates())
            .sink { [weak self] hasLyrics, enabled in self?.setVisible(hasLyrics && enabled) }
            .store(in: &cancellables)
        Publishers.CombineLatest(model.$settings.map(\.textSize).removeDuplicates(),
                                 model.$maxPillWidth.removeDuplicates())
            .dropFirst()
            .sink { [weak self] _, _ in
                // Published values arrive before the property is set; lay out on the next turn.
                DispatchQueue.main.async { self?.layout(animated: false) }
            }
            .store(in: &cancellables)
        model.$settings.map(\.isLocked).removeDuplicates().dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.lock.tick() } }
            .store(in: &cancellables)
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.updateMaxWidth()
                self?.layout(animated: false)
            }
        })
        layout(animated: false)
    }

    var actions: OverlayActions {
        OverlayActions(
            lock: { [weak self] in self?.model.isLocked = true },
            unlock: { [weak self] in self?.model.isLocked = false },
            smaller: { [weak self] in self?.model.stepTextSize(-1) },
            larger: { [weak self] in self?.model.stepTextSize(1) },
            close: { [weak self] in self?.model.overlayEnabled = false },
            setOpacity: { [weak self] in self?.model.glassOpacity = $0 },
            dragChanged: { [weak self] in self?.dragChanged() },
            dragEnded: { [weak self] in self?.dragEnded() },
            adjustSync: { [weak self] in self?.model.adjustOffset(steps: $0, fromStrip: true) },
            resetSync: { [weak self] in self?.model.resetOffset() },
            reportWidth: { [weak self] in if $0 > 0 { self?.stripWidth = $0 } }
        )
    }

    // MARK: Menu and shortcuts

    func toggleShown() {
        model.overlayEnabled.toggle()
    }

    func toggleLocked() {
        model.isLocked.toggle()
    }

    func moveToDefaultPosition() {
        position.resetToDefault()
        store.save(nil)
        layout(animated: true)
    }

    // MARK: Visibility

    private func setVisible(_ visible: Bool) {
        if visible {
            layout(animated: false)
            panel.show()
            lock.setActive(true)
            mover.setActive(true)
        } else {
            lock.setActive(false)
            mover.setActive(false)
            panel.hide()
        }
    }

    // MARK: Position

    /// The screen the pill rests on: the saved display if it is connected, else the main screen.
    private func restingScreen() -> NSScreen {
        if let uuid = position.saved?.displayUUID, let screen = PositionStore.screen(withUUID: uuid) {
            return screen
        }
        return NSScreen.screens.first ?? NSScreen.main!
    }

    private func layout(animated: Bool) {
        guard drag == nil else { return }
        let screen = restingScreen()
        let uuid = PositionStore.uuid(of: screen) ?? ""
        let pillSize = ScreenSize(width: model.maxPillWidth,
                                  height: ReelLayout.pillHeight(hoverAmount: 1, size: model.textSize))
        let resting = position.restingAnchor(displayUUID: uuid, screenFrame: ScreenRect(screen.frame),
                                             visibleFrame: ScreenRect(screen.visibleFrame), pillSize: pillSize,
                                             extraTop: OverlayPanel.chromeArea)
        let shown = position.shownAnchor(resting: resting, fullScreen: mover.isFullScreen,
                                         screenFrame: ScreenRect(screen.frame))
        setAnchor(shown.cgPoint, animated: animated)
    }

    private func setAnchor(_ point: NSPoint, animated: Bool) {
        anchor = point
        let frame = OverlayPanel.frame(anchor: point, maxPillWidth: model.maxPillWidth, textSize: model.textSize)
        guard frame != panel.frame else { return }
        if animated, panel.isVisible {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: Drag (grip, or the pill body while unlocked)

    private func dragChanged() {
        let mouse = NSEvent.mouseLocation
        if drag == nil {
            drag = (mouse, anchor)
            lock.isDragging = true
        }
        guard let drag else { return }
        setAnchor(NSPoint(x: drag.anchor.x + mouse.x - drag.mouse.x,
                          y: drag.anchor.y + mouse.y - drag.mouse.y), animated: false)
    }

    private func dragEnded() {
        guard let start = drag else { return }
        drag = nil
        lock.isDragging = false
        let moved = hypot(anchor.x - start.anchor.x, anchor.y - start.anchor.y)
        guard moved >= 2 else { // a click, not a drag: never save (the spot may be lifted)
            layout(animated: false)
            return
        }
        guard let screen = PositionStore.screen(containing: anchor), let uuid = PositionStore.uuid(of: screen) else {
            layout(animated: true)
            return
        }
        let pillSize = ScreenSize(width: model.maxPillWidth,
                                  height: ReelLayout.pillHeight(hoverAmount: 1, size: model.textSize))
        let clamped = OverlayPlacement.clamp(anchor: ScreenPoint(anchor), pillSize: pillSize,
                                             extraTop: OverlayPanel.chromeArea, in: ScreenRect(screen.frame))
        store.save(position.dragEnded(at: clamped, displayUUID: uuid))
        Log.shared.info("position saved")
        mover.check()
        layout(animated: true)
    }

    // MARK: Hit areas for the mouse tracker

    private func areas() -> LockController.Areas? {
        guard panel.isVisible else { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        let width: CGFloat
        let height: CGFloat
        if model.overlayState == .lyrics {
            width = model.currentPillWidth(at: now)
            height = ReelLayout.pillHeight(hoverAmount: model.hoverAmount(at: now), size: model.textSize)
        } else {
            width = model.contentSize.width
            height = model.contentSize.height
        }
        let pill = NSRect(x: anchor.x - width / 2, y: anchor.y, width: width, height: height)
        let chromeWidth: CGFloat = model.isLocked ? 120 : stripWidth + 8
        let chrome = NSRect(x: anchor.x - chromeWidth / 2, y: pill.maxY + HoverStrip.gap,
                            width: chromeWidth, height: HoverStrip.height)
        return LockController.Areas(pill: pill, chrome: chrome)
    }
}

/// Lays out the chrome (hover strip or Unlock) above the pill, and the locked hint below it.
/// Shared by the live panel and the snapshot renderer.
struct OverlayStack<Pill: View>: View {
    var chrome: OverlayChrome
    var opacity: Double
    var sync = SyncStripState()
    var actions: OverlayActions
    var mode: GlassBackground.Mode = .blur
    @ViewBuilder var pill: () -> Pill

    var body: some View {
        VStack(spacing: HoverStrip.gap) {
            ZStack {
                if chrome == .strip {
                    HoverStrip(opacity: opacity, sync: sync, actions: actions, mode: mode)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                } else if chrome == .unlock {
                    UnlockButton(action: actions.unlock, mode: mode)
                        .transition(.opacity.combined(with: .offset(y: 6)))
                }
            }
            .frame(height: HoverStrip.height)
            pill()
                .overlay(alignment: .bottom) {
                    if chrome == .unlock {
                        LockedHint()
                            .offset(y: LockedHint.height + 8)
                            .transition(.opacity)
                    }
                }
        }
        .animation(.easeOut(duration: 0.25), value: chrome)
    }
}

/// Puts the overlay at the bottom centre of the panel (its anchor), with the chrome above it.
private struct PanelRoot: View {
    @ObservedObject var model: AppModel
    let actions: OverlayActions

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            OverlayStack(chrome: chrome, opacity: model.glassOpacity, sync: syncState, actions: actions) {
                content
                    .gesture(model.isLocked ? nil : DragGesture(minimumDistance: 3)
                        .onChanged { _ in actions.dragChanged() }
                        .onEnded { _ in actions.dragEnded() })
                    .overlay(alignment: .top) {
                        if let toast = model.offsetToast, chrome != .strip {
                            OffsetToast(text: toast)
                                .offset(y: -(OffsetToastLayout.gap + 24))
                                .transition(.opacity)
                        }
                    }
                    .animation(.easeOut(duration: 0.2), value: model.offsetToast)
            }
        }
        .padding(.bottom, OverlayPanel.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        switch model.overlayState {
        case .lyrics:
            PillView(model: model)
        case .notTimed:
            NotTimedView(lines: model.plainLines, first: model.plainFirst, style: style,
                         theme: model.settings.theme, design: model.settings.font.nsDesign,
                         maxWidth: model.maxPillWidth)
                .background(ScrollCatcher { model.scrollPlain(by: $0) })
                .background(SizeReporter(model: model))
        default:
            StateView(state: model.overlayState, style: style)
                .background(SizeReporter(model: model))
        }
    }

    private var style: StateStyle {
        StateStyle(textSize: model.textSize, background: model.settings.background,
                   glassOpacity: model.glassOpacity)
    }

    private var syncState: SyncStripState {
        SyncStripState(offset: model.currentOffset, availability: model.syncAvailability,
                       saved: model.syncSaved, highlighted: model.syncHighlighted,
                       reduceMotion: model.reduceMotion)
    }

    private var chrome: OverlayChrome {
        if model.isLocked { return model.isOptionUnlocking ? .unlock : .none }
        return model.isHovered ? .strip : .none
    }
}

enum OffsetToastLayout {
    static let gap: CGFloat = 6
}

/// Tells the model how big a state view is, for the mouse tracker's hit test.
private struct SizeReporter: View {
    let model: AppModel

    var body: some View {
        GeometryReader { g in
            Color.clear
                .onAppear { model.contentSize = g.size }
                .onChange(of: g.size) { _, size in model.contentSize = size }
        }
    }
}
