import AppKit
import LyricsCore
import SwiftUI

/// How the non-lyrics states look: the glass (or Shadow only) and the text size.
struct StateStyle {
    var textSize: Double = 30
    var background: Settings.Background = .glass
    var glassOpacity: Double = 0.78
    var glass: GlassBackground.Mode = .blur

    var unit: CGFloat { textSize / ReelLayout.baseTextSize }
}

/// The copy for every state (spec section 5; no "extension" wording).
enum StateCopy {
    static func finding(_ title: String) -> String { "Finding lyrics for \(title)" }
    static let nothingPlaying = "LyricsKu · Nothing playing"
    static func noLyricsHeading(_ title: String) -> String { "No lyrics found for \u{201C}\(title)\u{201D}" }
    static func noLyricsText(artist: String, instrumental: Bool) -> String {
        let lead = artist.isEmpty ? "" : "\(artist). "
        return instrumental ? "\(lead)Instrumental: no lyrics to show." : "\(lead)The lyrics library has no entry for this song yet."
    }
    static let unreachableHeading = "Can't reach the lyrics service"
    static let unreachableText = "No internet or LRCLIB is down. Trying again in 30 s."
    static let waitingHeading = "Waiting for Chrome"
    static let javascriptOffText = "In Chrome, turn on View > Developer > Allow JavaScript from Apple Events."
    static let automationDeniedText = "Allow LyricsKu to control Chrome: System Settings > Privacy & Security > Automation."
}

/// Everything that is not the reel: a mini pill, or a message pill with a heading.
struct StateView: View {
    let state: OverlayState
    var style = StateStyle()

    var body: some View {
        switch state {
        case .finding(let title):
            MiniPill(icon: .bars, text: StateCopy.finding(title), style: style)
        case .nothingPlaying:
            MiniPill(icon: .symbol("pause.fill"), text: StateCopy.nothingPlaying, style: style)
        case .noLyrics(let title, let artist, let instrumental):
            MessagePill(symbol: "magnifyingglass", tint: .white,
                        heading: StateCopy.noLyricsHeading(title),
                        text: StateCopy.noLyricsText(artist: artist, instrumental: instrumental), style: style)
        case .serviceUnreachable:
            MessagePill(symbol: "exclamationmark.triangle", tint: Self.amber,
                        heading: StateCopy.unreachableHeading, text: StateCopy.unreachableText, style: style)
        case .waitingForChrome(let reason):
            MessagePill(symbol: "powerplug", tint: Self.amber, heading: StateCopy.waitingHeading,
                        text: reason == .javascriptOff ? StateCopy.javascriptOffText : StateCopy.automationDeniedText,
                        style: style)
        case .lyrics, .notTimed, .hidden:
            EmptyView()
        }
    }

    static let amber = Color(red: 1, green: 0.86, blue: 0.58)
}

/// The glass behind a state view, or nothing for "Shadow only".
struct StateBackground: View {
    var cornerRadius: CGFloat
    var style: StateStyle

    var body: some View {
        if style.background == .glass {
            GlassBackground(cornerRadius: cornerRadius, opacity: style.glassOpacity, mode: style.glass)
        }
    }
}

/// One line with an icon: "Finding lyrics for …", "LyricsKu · Nothing playing".
struct MiniPill: View {
    enum Icon {
        case bars
        case symbol(String)
    }

    let icon: Icon
    let text: String
    var style = StateStyle()

    var body: some View {
        let u = style.unit
        HStack(spacing: 8 * u) {
            switch icon {
            case .bars: BarsIcon().frame(width: 15 * u, height: 12 * u)
            case .symbol(let name): Image(systemName: name).font(.system(size: 11 * u, weight: .bold))
            }
            Text(text)
                .font(.system(size: 14 * u, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(.white.opacity(0.88))
        .modifier(TextShadow(heavy: style.background == .shadowOnly))
        .padding(.horizontal, 16 * u)
        .frame(height: 34 * u)
        .background(StateBackground(cornerRadius: 17 * u, style: style))
    }
}

/// The three-bars mark from the menu bar icon.
struct BarsIcon: View {
    var body: some View {
        GeometryReader { g in
            let h = g.size.height / 6
            VStack(alignment: .center, spacing: h) {
                Capsule().frame(width: g.size.width, height: h)
                Capsule().frame(width: g.size.width * 0.7, height: h)
                Capsule().frame(width: g.size.width * 0.85, height: h)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Icon + heading on one line, then one line of text (no lyrics, unreachable, waiting for Chrome).
struct MessagePill: View {
    let symbol: String
    var tint: Color = .white
    let heading: String
    let text: String
    var style = StateStyle()

    var body: some View {
        let u = style.unit
        VStack(spacing: 6 * u) {
            HStack(spacing: 8 * u) {
                Image(systemName: symbol)
                    .font(.system(size: 15 * u, weight: .semibold))
                    .foregroundStyle(tint)
                Text(heading)
                    .font(.system(size: 20 * u, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Text(text)
                .font(.system(size: 13 * u))
                .foregroundStyle(.white.opacity(0.72))
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .modifier(TextShadow(heavy: style.background == .shadowOnly))
        .padding(.horizontal, 28 * u)
        .padding(.vertical, 14 * u)
        .frame(maxWidth: 760 * u)
        .fixedSize(horizontal: false, vertical: true)
        .background(StateBackground(cornerRadius: 18 * u, style: style))
    }
}
