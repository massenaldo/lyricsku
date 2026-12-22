import AppKit
import LyricsCore
import SwiftUI

/// What the strip's controls do. The overlay controller fills it in; snapshots use the no-op default.
struct OverlayActions {
    var lock: () -> Void = {}
    var unlock: () -> Void = {}
    var smaller: () -> Void = {}
    var larger: () -> Void = {}
    var close: () -> Void = {}
    var setOpacity: (Double) -> Void = { _ in }
    /// Called on every drag movement; the controller reads `NSEvent.mouseLocation` itself, because the
    /// window moves under the gesture.
    var dragChanged: () -> Void = {}
    var dragEnded: () -> Void = {}
    /// The sync stepper: one 0.5 s step (+1 or -1), and back to 0.0 s.
    var adjustSync: (Int) -> Void = { _ in }
    var resetSync: () -> Void = {}
    /// The strip's measured width, for the mouse tracker's hit area.
    var reportWidth: (CGFloat) -> Void = { _ in }
}

/// What the strip's sync stepper shows. Filled from `AppModel`; snapshots build it by hand.
struct SyncStripState: Equatable {
    var offset: Double = 0
    var availability: SyncControl.Availability = .enabled
    /// "Sync" reads "Saved" while true.
    var saved = false
    /// The value cell is lit while true.
    var highlighted = false
    var reduceMotion = false
}

/// Which chrome shows above the pill.
enum OverlayChrome: Equatable {
    case none
    /// Unlocked and hovered.
    case strip
    /// Locked, hovered with Option held: only Unlock, plus the hint below the pill.
    case unlock
}

/// Shared look of the strip and the Unlock button: `rgba(18,19,22,0.9)` + blur, radius 10.
private struct ChromeBackground: View {
    var mode: GlassBackground.Mode

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack {
            if mode == .blur { ChromeBlur().clipShape(shape) }
            shape.fill(Color(red: 18 / 255, green: 19 / 255, blue: 22 / 255).opacity(0.9))
            shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 4)
    }
}

private struct ChromeBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// The hover strip: grip, lock, A−, A+, opacity slider (0–100%, the user's choice), sync stepper, close.
/// 36 pt high.
struct HoverStrip: View {
    static let height: CGFloat = 36
    /// Gap between the strip and the pill.
    static let gap: CGFloat = 8

    var opacity: Double
    var sync = SyncStripState()
    var actions = OverlayActions()
    var mode: GlassBackground.Mode = .blur

    var body: some View {
        HStack(spacing: 10) {
            grip
            divider
            iconButton("lock.open", help: "Lock in place (click-through)", action: actions.lock)
            divider
            textButton("A−", help: "Smaller text", action: actions.smaller)
            textButton("A+", help: "Larger text", action: actions.larger)
            divider
            Image(systemName: "circle.lefthalf.filled")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            MiniSlider(value: opacity, range: Settings.glassOpacityRange, onChange: actions.setOpacity)
                .frame(width: 64, height: 26)
                .help("Background opacity \(Int((opacity * 100).rounded()))%")
            divider
            SyncStepper(state: sync, adjust: actions.adjustSync, reset: actions.resetSync)
            divider
            iconButton("xmark", help: "Hide lyrics (⌃⌥⌘L brings them back)", action: actions.close)
        }
        .padding(.horizontal, 12)
        .frame(height: Self.height)
        .background(GeometryReader { g in
            Color.clear
                .onAppear { actions.reportWidth(g.size.width) }
                .onChange(of: g.size.width) { _, width in actions.reportWidth(width) }
        })
        .background(ChromeBackground(mode: mode))
        .environment(\.colorScheme, .dark)
    }

    private var grip: some View {
        HStack(spacing: 5) {
            GripDots()
            Text("Drag")
                .font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(.white.opacity(0.85))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in actions.dragChanged() }
            .onEnded { _ in actions.dragEnded() })
        .help("Drag to move")
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.18))
            .frame(width: 1, height: 16)
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 22, height: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.9))
        .help(help)
    }

    private func textButton(_ title: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .frame(minWidth: 24, minHeight: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.9))
        .help(help)
    }
}

/// "Sync  −  0.0 s  +": 140 pt wide, so the strip never changes width.
private struct SyncStepper: View {
    static let mint = Color(red: 0x86 / 255, green: 0xE3 / 255, blue: 0xCD / 255)

    var state: SyncStripState
    var adjust: (Int) -> Void
    var reset: () -> Void
    @State private var pointingAtValue = false

    private var enabled: Bool { state.availability.isEnabled }
    private var isZero: Bool { SyncControl.valueText(state.offset) == "0.0 s" }

    var body: some View {
        HStack(spacing: 0) {
            Text(SyncControl.label(saved: state.saved))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(state.saved && enabled ? Self.mint : Color.white.opacity(enabled ? 0.72 : 0.38))
                .frame(width: 36, alignment: .leading)
            stepButton("−", enabled: enabled && SyncControl.canDecrease(state.offset),
                       help: state.availability.helpText ?? "Lyrics too late? Show them 0.5 s earlier",
                       label: "Show lyrics 0.5 seconds earlier") { adjust(-1) }
            valueButton
            stepButton("+", enabled: enabled && SyncControl.canIncrease(state.offset),
                       help: state.availability.helpText ?? "Lyrics too early? Show them 0.5 s later",
                       label: "Show lyrics 0.5 seconds later") { adjust(1) }
        }
        .frame(height: 28)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Sync offset")
    }

    private func stepButton(_ glyph: String, enabled: Bool, help: String, label: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(glyph)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 26, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(SyncButtonStyle())
        .foregroundStyle(.white.opacity(0.9))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .help(help)
        .accessibilityLabel(label)
    }

    private var valueButton: some View {
        let canReset = enabled && !isZero
        return Button(action: reset) {
            Text(SyncControl.valueCellText(state.offset, pointed: pointingAtValue && enabled))
                .font(.system(size: 13, weight: isZero ? .medium : .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(!enabled ? 0.38 : isZero ? 0.62 : 0.95))
                .lineLimit(1)
                .fixedSize()
                .frame(width: 64, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Self.mint.opacity(state.highlighted ? 0.18 : 0))
                )
                .animation(state.reduceMotion ? nil : .easeOut(duration: 0.2), value: state.highlighted)
                .contentShape(Rectangle())
        }
        .buttonStyle(SyncButtonStyle())
        .disabled(!canReset)
        .onHover { pointingAtValue = $0 }
        .help(!enabled ? (state.availability.helpText ?? "")
              : isZero ? "Saved for this song" : "Click to reset to 0.0 s")
        .accessibilityLabel(SyncControl.valueAccessibilityLabel(state.offset))
    }
}

/// Plain button with the strip's hover (white 12%) and pressed (white 24%) backgrounds, radius 6.
private struct SyncButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverBackground(pressed: configuration.isPressed) { configuration.label }
    }

    private struct HoverBackground<Content: View>: View {
        var pressed: Bool
        @ViewBuilder var content: () -> Content
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            content()
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(!isEnabled ? 0 : pressed ? 0.24 : hovering ? 0.12 : 0))
                )
                .onHover { hovering = $0 }
        }
    }
}

/// Six dots, 2 × 3, like the mockup's drag handle.
private struct GripDots: View {
    var body: some View {
        VStack(spacing: 2.5) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 2.5) {
                    Circle().frame(width: 3, height: 3)
                    Circle().frame(width: 3, height: 3)
                }
            }
        }
    }
}

/// A small white slider drawn in SwiftUI (the AppKit-backed `Slider` does not render in snapshots).
struct MiniSlider: View {
    var value: Double
    var range: ClosedRange<Double>
    var onChange: (Double) -> Void = { _ in }
    var tint: Color = .white
    var track: Color = .white.opacity(0.28)

    var body: some View {
        GeometryReader { g in
            let knob: CGFloat = 12
            let span = max(1, g.size.width - knob)
            let t = (min(max(value, range.lowerBound), range.upperBound) - range.lowerBound)
                / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(track).frame(height: 3)
                Capsule().fill(tint).frame(width: knob / 2 + span * t, height: 3)
                Circle().fill(Color.white)
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 0.5)
                    .offset(x: span * t)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let f = min(max((drag.location.x - knob / 2) / span, 0), 1)
                onChange(range.lowerBound + (range.upperBound - range.lowerBound) * f)
            })
        }
    }
}

/// Locked + Option held: the only control.
struct UnlockButton: View {
    var action: () -> Void = {}
    var mode: GlassBackground.Mode = .blur

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "lock")
                    .font(.system(size: 12, weight: .semibold))
                Text("Unlock")
                    .font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 12)
            .frame(height: HoverStrip.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.92))
        .background(ChromeBackground(mode: mode))
    }
}

/// The hint under a locked pill while Option is held.
struct LockedHint: View {
    static let height: CGFloat = 24

    var body: some View {
        Text("Locked: clicks go to the window underneath")
            .font(.system(size: 12, weight: .regular))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 10)
            .frame(height: Self.height)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color(red: 18 / 255, green: 19 / 255, blue: 22 / 255).opacity(0.92))
            )
    }
}
