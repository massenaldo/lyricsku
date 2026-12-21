import AppKit
import LyricsCore
import SwiftUI

/// Plain lyrics (spec 5, 6.5): a "Not timed" chip and three lines; on hover, the scroll wheel or
/// trackpad moves through the rest.
struct NotTimedView: View {
    static let visibleLines = 3

    let lines: [String]
    /// The first line shown.
    var first: Int = 0
    var style = StateStyle()
    var theme: LyricTheme = .white
    var design: NSFontDescriptor.SystemDesign = .default
    var maxWidth: CGFloat = 820

    var body: some View {
        let u = style.unit
        VStack(spacing: 4 * u) {
            Text("Not timed")
                .font(.system(size: 11 * u, weight: .semibold))
                .foregroundStyle(StateView.amber)
                .padding(.horizontal, 7 * u)
                .padding(.vertical, 2 * u)
                .overlay(RoundedRectangle(cornerRadius: 5 * u).strokeBorder(StateView.amber.opacity(0.7), lineWidth: 1))
                .padding(.bottom, 2 * u)
            ForEach(Array(shown.enumerated()), id: \.offset) { i, line in
                Text(line.isEmpty ? ReelView.breakText : line)
                    .font(Font(ReelView.nsFont(size: 19 * u, weight: .regular, design: design) as CTFont))
                    .foregroundStyle(i == Self.visibleLines - 1 ? Color.white.opacity(0.62) : theme.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .truncationMode(.tail)
            }
        }
        .modifier(TextShadow(heavy: style.background == .shadowOnly))
        .padding(.horizontal, 30 * u)
        .padding(.vertical, 12 * u)
        .frame(maxWidth: maxWidth)
        .background(StateBackground(cornerRadius: 18 * u, style: style))
    }

    private var shown: [String] {
        guard !lines.isEmpty else { return [] }
        let start = min(max(0, first), max(0, lines.count - Self.visibleLines))
        return Array(lines[start..<min(lines.count, start + Self.visibleLines)])
    }
}

/// Catches scroll-wheel and trackpad scrolling over a view and reports whole lines.
struct ScrollCatcher: NSViewRepresentable {
    var onLines: (Int) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let v = CatcherView()
        v.onLines = onLines
        return v
    }

    func updateNSView(_ nsView: CatcherView, context: Context) {
        nsView.onLines = onLines
    }

    final class CatcherView: NSView {
        var onLines: (Int) -> Void = { _ in }
        private var pending: CGFloat = 0

        override func scrollWheel(with event: NSEvent) {
            // Trackpads report points; a wheel reports lines.
            let step: CGFloat = event.hasPreciseScrollingDeltas ? 24 : 1
            pending -= event.scrollingDeltaY / step
            let whole = Int(pending.rounded(.towardZero))
            if whole != 0 {
                pending -= CGFloat(whole)
                onLines(whole)
            }
        }
    }
}
