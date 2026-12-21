import AppKit
import SwiftUI

/// The pill's glass (spec 6.1): HUD blur, a dark tint at the opacity setting, a thin edge and a soft shadow.
struct GlassBackground: View {
    enum Mode {
        /// Live blur of what is behind the window.
        case blur
        /// Flat tint only, for `--snapshot` (the blur does not render off screen).
        case flat
    }

    var cornerRadius: CGFloat = 18
    /// 0.75...0.95. Changes the glass only, never the text.
    var opacity: Double = 0.78
    var mode: Mode = .blur

    static let tint = Color(red: 18 / 255, green: 19 / 255, blue: 22 / 255)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            if mode == .blur {
                VisualEffectBlur()
            }
            Self.tint.opacity(opacity)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        .shadow(color: .black.opacity(0.28), radius: 16, x: 0, y: 10) // CSS 0 10 32 ≈ radius 16
    }
}

/// `NSVisualEffectView`, material `.hudWindow`, blending `.behindWindow`, state `.active`
/// (so it does not dim when LyricsKu is not the active app).
private struct VisualEffectBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
