import AppKit
import LyricsCore
import SwiftUI

/// The settings rows of the menu-bar menu (spec 8, from `07-menu-*.png` minus "Style"): text size, font,
/// colour, background, opacity, then the sync offset. Hosted in one `NSMenuItem.view`.
/// Everything is drawn in SwiftUI (no AppKit-backed controls), so the snapshot renderer can draw it too.
struct MenuRows: View {
    @ObservedObject var model: AppModel
    static let width: CGFloat = 316

    var body: some View {
        MenuRowsContent(settings: model.settings, offset: model.currentOffset, hasSong: model.hasSong,
                        update: { model.settings = $0 }, adjustOffset: { model.adjustOffset(steps: $0) })
    }
}

/// The rows as a pure view of the settings.
struct MenuRowsContent: View {
    var settings: Settings
    var offset: Double
    var hasSong: Bool
    var update: (Settings) -> Void = { _ in }
    var adjustOffset: (Int) -> Void = { _ in }

    private let labelWidth: CGFloat = 92

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            row("Text size") {
                HStack(spacing: 10) {
                    SmallButton(title: "−", enabled: settings.textSize > Settings.textSizeRange.lowerBound) {
                        change { $0.textSize -= Settings.textSizeStep }
                    }
                    Text("\(Int(settings.textSize)) pt")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .frame(minWidth: 44)
                    SmallButton(title: "+", enabled: settings.textSize < Settings.textSizeRange.upperBound) {
                        change { $0.textSize += Settings.textSizeStep }
                    }
                }
            }
            row("Font") {
                Segmented(options: Settings.FontChoice.allCases, selected: settings.font, title: \.title) { f in
                    change { $0.font = f }
                }
            }
            row("Colour") {
                HStack(spacing: 12) {
                    ForEach(LyricTheme.allCases, id: \.self) { theme in
                        Button { change { $0.theme = theme } } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(theme.color)
                                    .frame(width: 14, height: 14)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
                                    .overlay(Circle().strokeBorder(Color.accentColor,
                                                                   lineWidth: settings.theme == theme ? 2 : 0)
                                        .padding(-2))
                                Text(theme.title).font(.system(size: 12))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            row("Background") {
                Segmented(options: Settings.Background.allCases, selected: settings.background, title: \.title) { b in
                    change { $0.background = b }
                }
            }
            row("Opacity") {
                HStack(spacing: 10) {
                    MiniSlider(value: settings.glassOpacity, range: Settings.glassOpacityRange,
                               onChange: { v in change { $0.glassOpacity = v } },
                               tint: .accentColor, track: Color.primary.opacity(0.18))
                        .frame(height: 20)
                    Text("\(Int((settings.glassOpacity * 100).rounded()))%")
                        .font(.system(size: 12).monospacedDigit())
                        .frame(width: 36, alignment: .trailing)
                }
                .opacity(settings.background == .glass ? 1 : 0.4)
            }
            Divider().padding(.vertical, 2)
            row("Sync offset") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        SmallButton(title: "−0.5 s", enabled: hasSong && offset > -OffsetStore.limit) { adjustOffset(-1) }
                        Text(AppModel.offsetText(offset))
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .frame(minWidth: 52)
                        SmallButton(title: "+0.5 s", enabled: hasSong && offset < OffsetStore.limit) { adjustOffset(1) }
                    }
                    Text("Lyrics come too early: press +0.5\u{00A0}s. Too late: press −0.5\u{00A0}s. Saved for this song.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(width: MenuRows.width, alignment: .leading)
    }

    private func change(_ edit: (inout Settings) -> Void) {
        var s = settings
        edit(&s)
        update(s)
    }

    private func row<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.system(size: 13))
                .frame(width: labelWidth, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }
}

/// A rounded button drawn in SwiftUI.
private struct SmallButton: View {
    let title: String
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 8)
                .frame(minWidth: 26, minHeight: 22)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.10)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// A segmented control drawn in SwiftUI.
private struct Segmented<Option: Hashable>: View {
    let options: [Option]
    let selected: Option
    let title: KeyPath<Option, String>
    let pick: (Option) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                Button { pick(option) } label: {
                    Text(option[keyPath: title])
                        .font(.system(size: 12, weight: option == selected ? .semibold : .regular))
                        .padding(.horizontal, 8)
                        .frame(minHeight: 22)
                        .background(RoundedRectangle(cornerRadius: 5)
                            .fill(option == selected ? Color.primary.opacity(0.16) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
    }
}
