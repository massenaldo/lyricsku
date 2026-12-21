import AppKit
import LyricsCore
import SwiftUI

/// Draws the reel rows exactly as `ReelLayout` returns them. No layout maths here.
struct ReelView: View {
    let rows: [RowLayout]
    let lines: [LyricLine]
    /// Text size in points (30 by default).
    let textSize: CGFloat
    /// The widest a line may be at scale 1 before it shrinks to 0.8× and then truncates.
    let maxLineWidth: CGFloat
    let height: CGFloat
    var design: NSFontDescriptor.SystemDesign = .default
    /// "Shadow only" background: a heavier dark outline instead of the glass (spec 6.1).
    var shadowOnly = false

    static let breakText = "· · ·"
    static let shadow = Color.black.opacity(0.35)

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                ForEach(rows, id: \.lineIndex) { row in
                    line(row)
                        .position(x: geo.size.width / 2, y: row.y)
                }
            }
        }
        .frame(height: height)
        .mask(Self.fadeMask(height: height))
    }

    @ViewBuilder
    private func line(_ row: RowLayout) -> some View {
        let text = row.isBreak ? Self.breakText : lines[row.lineIndex].text
        let width = maxLineWidth / max(row.scale, 0.01)
        // Weight crossfade mid-move (spec 6.2): one layer whose weight blends from regular to semibold by
        // the semibold amount. Two stacked layers of different widths ghost when both are half visible.
        let font = Self.font(size: textSize, semibold: row.semibold, design: design)
        ZStack {
            layer(text, font: font, color: row.unsungColor, width: width)
            // Karaoke fill: the same text in the sung colour, clipped left to right.
            if !row.isBreak, row.fill > 0 {
                layer(text, font: font, color: row.sungColor, width: width)
                    .mask(alignment: .leading) {
                        GeometryReader { g in
                            Rectangle().frame(width: g.size.width * row.fill)
                        }
                    }
                    .opacity(row.semibold) // spec 6.2: same opacity as the semibold amount
            }
        }
        .opacity(row.isBreak ? row.opacity * 0.6 : row.opacity)
        .scaleEffect(row.scale)
        .modifier(TextShadow(heavy: shadowOnly))
    }

    private func layer(_ text: String, font: Font, color: RGB, width: CGFloat) -> some View {
        Text(text)
            .font(font)
            .foregroundStyle(Color(red: color.r, green: color.g, blue: color.b))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: width)
    }

    /// The system font is variable, so any weight between regular and semibold renders smoothly.
    /// Quantised to 1/20 steps, so at most 21 fonts per size are ever made.
    static func font(size: CGFloat, semibold: Double, design: NSFontDescriptor.SystemDesign = .default) -> Font {
        let step = (min(1, max(0, semibold)) * 20).rounded() / 20
        let regular = NSFont.Weight.regular.rawValue
        let weight = regular + (NSFont.Weight.semibold.rawValue - regular) * step
        return Font(nsFont(size: size, weight: NSFont.Weight(rawValue: weight), design: design) as CTFont)
    }

    /// The system font in the chosen design (System / Rounded / Serif, spec 8).
    static func nsFont(size: CGFloat, weight: NSFont.Weight, design: NSFontDescriptor.SystemDesign) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard design != .default, let d = base.fontDescriptor.withDesign(design) else { return base }
        return NSFont(descriptor: d, size: size) ?? base
    }

    /// 10 pt fade at the top and bottom of the glass, so lines never hard-cut.
    static func fadeMask(height: CGFloat) -> some View {
        let edge = min(0.5, 10 / max(height, 1))
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: edge),
                .init(color: .black, location: 1 - edge),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

/// Text shadow `0 1 2 rgba(0,0,0,0.35)`, or for "Shadow only" a 4 px dark outline so the lines read on
/// bright video and wallpapers without the pill.
struct TextShadow: ViewModifier {
    var heavy: Bool

    func body(content: Content) -> some View {
        if heavy {
            content
                .shadow(color: .black.opacity(0.85), radius: 2, x: 0, y: 0)
                .shadow(color: .black.opacity(0.6), radius: 4, x: 0, y: 1)
        } else {
            content.shadow(color: ReelView.shadow, radius: 1, x: 0, y: 1)
        }
    }
}
