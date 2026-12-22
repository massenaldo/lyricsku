import AppKit
import LyricsCore
import SwiftUI

/// `LyricsKu --snapshot <dir>`: renders fixed pill frames to PNG at 2x, on a flat dark and a flat white
/// background (the blur does not render off screen). Used by CI for design review.
@MainActor
enum SnapshotRenderer {
    /// Invented lines, as in the design mockups ("Midnight Signal" by "Dummy Artist").
    static let lines: [LyricLine] = [
        LyricLine(time: 10, text: "I keep the window open for a signal I don't know"),
        LyricLine(time: 14, text: "Midnight, you're a frequency I almost understand"),
        LyricLine(time: 18, text: "Tuning every heartbeat with the dial in my hand"),
        LyricLine(time: 22, text: "Say it once, say it slow"),
        LyricLine(time: 25, text: "I'll be listening below"),
    ]

    static let backgrounds: [(name: String, color: Color)] = [
        ("dark", Color(red: 0.11, green: 0.12, blue: 0.13)),
        ("white", .white),
    ]

    struct Shot {
        var name: String
        var frame: PillFrame
        var chrome: OverlayChrome = .none
        var sync = SyncStripState()
    }

    static var shots: [Shot] {
        var out: [Shot] = []
        // Soft roll from line 0 to line 1. `progress` is the eased roll value, so the slots can be
        // compared directly with the table.
        for p in [0.0, 0.25, 0.5, 0.75, 1.0] {
            out.append(Shot(
                name: "roll-\(String(format: "%.2f", p))",
                frame: PillFrame(lines: lines, currentIndex: 1, fromIndex: 0, kind: .roll,
                                 progress: p, progressIsEased: true, currentFill: p < 1 ? 0 : 0.45)
            ))
        }
        out.append(Shot(
            name: "hover-1.00",
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, hoverAmount: 1)
        ))
        // Compare with docs/design/png/05-hover-unlocked.png and 06-hover-locked-option.png.
        out.append(Shot(
            name: "hover-unlocked",
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, hoverAmount: 1),
            chrome: .strip
        ))
        let hovered = PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, hoverAmount: 1)
        out.append(Shot(name: "strip-offset-saved", frame: hovered, chrome: .strip,
                        sync: SyncStripState(offset: 0.5, saved: true, highlighted: true)))
        out.append(Shot(name: "strip-offset-limit", frame: hovered, chrome: .strip,
                        sync: SyncStripState(offset: OffsetStore.limit)))
        out.append(Shot(name: "strip-offset-nottimed", frame: hovered, chrome: .strip,
                        sync: SyncStripState(availability: .needsTimedLyrics)))
        out.append(Shot(
            name: "locked-option",
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45),
            chrome: .unlock
        ))
        out.append(Shot(
            name: "before-first-line",
            frame: PillFrame(lines: lines, currentIndex: nil)
        ))
        return out
    }

    /// The states (compare `docs/design/png/09-state-*.png`), the themes and Shadow only.
    static var stateShots: [(name: String, view: AnyView)] {
        let plain = NotTimedText.lines("""
        Static on the radio, porch light burning low
        I keep the window open for a signal I don't know
        Midnight, you're a frequency I almost understand
        Tuning every heartbeat with the dial in my hand
        """)
        let style = StateStyle(glass: .flat)
        func state(_ s: OverlayState) -> AnyView { AnyView(StateView(state: s, style: style)) }
        var shots: [(String, AnyView)] = [
            ("state-1-nothing-playing", state(.nothingPlaying)),
            ("state-2-finding", state(.finding(title: "Midnight Signal"))),
            ("state-3-no-lyrics", state(.noLyrics(title: "Midnight Signal", artist: "Dummy Artist", instrumental: false))),
            ("state-3b-instrumental", state(.noLyrics(title: "Midnight Signal", artist: "Dummy Artist", instrumental: true))),
            ("state-4-not-timed", AnyView(NotTimedView(lines: plain, style: style))),
            ("state-5-waiting-javascript", state(.waitingForChrome(.javascriptOff))),
            ("state-5b-waiting-automation", state(.waitingForChrome(.automationDenied))),
            ("state-6-unreachable", state(.serviceUnreachable)),
        ]
        for theme in [LyricTheme.mint, .amber] {
            shots.append(("theme-\(theme.rawValue)", AnyView(PillContent(
                frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, theme: theme), glass: .flat))))
        }
        shots.append(("background-shadow-only", AnyView(PillContent(
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, background: .shadowOnly), glass: .flat))))
        shots.append(("font-rounded", AnyView(PillContent(
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, font: .rounded), glass: .flat))))
        shots.append(("font-serif", AnyView(PillContent(
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45, font: .serif), glass: .flat))))
        shots.append(("offset-toast", AnyView(PillContent(
            frame: PillFrame(lines: lines, currentIndex: 1, currentFill: 0.45), glass: .flat)
            .overlay(alignment: .top) { OffsetToast(text: "+0.5 s").offset(y: -30) })))
        return shots
    }

    /// Returns the process exit code.
    static func run(outputDirectory: String) -> Int32 {
        let dir = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var count = 0
            func write<V: View>(_ view: V, _ name: String) throws {
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                guard let image = renderer.nsImage,
                      let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
                else { throw SnapshotError.render(name) }
                try png.write(to: dir.appendingPathComponent("\(name).png"), options: .atomic)
                count += 1
            }
            for background in backgrounds {
                for shot in shots {
                    let view = OverlayStack(chrome: shot.chrome, opacity: shot.frame.glassOpacity,
                                            sync: shot.sync, actions: OverlayActions(), mode: .flat) {
                        PillContent(frame: shot.frame, glass: .flat)
                    }
                        .padding(.horizontal, 40)
                        .padding(.top, shot.chrome == .none ? 40 - OverlayPanel.chromeArea : 24)
                        .padding(.bottom, 40)
                        .background(background.color)
                    try write(view, "\(background.name)-\(shot.name)")
                }
                for shot in stateShots {
                    try write(shot.view.padding(40).background(background.color), "\(background.name)-\(shot.name)")
                }
            }
            // The menu's settings rows, light and dark (compare 07-menu-light.png / 08-menu-dark.png).
            var settings = Settings()
            settings.theme = .mint
            for (name, scheme, color) in [("light", ColorScheme.light, Color(white: 0.95)),
                                          ("dark", ColorScheme.dark, Color(white: 0.17))] {
                let rows = MenuRowsContent(settings: settings, offset: 0.5, hasSong: true)
                    .padding(.vertical, 8)
                    .foregroundStyle(scheme == .dark ? Color.white : Color.black)
                    .background(color)
                    .environment(\.colorScheme, scheme)
                try write(rows, "menu-rows-\(name)")
            }
            print("snapshot: wrote \(count) PNGs to \(dir.path)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
            return 1
        }
    }

    enum SnapshotError: Error {
        case render(String)
    }
}
