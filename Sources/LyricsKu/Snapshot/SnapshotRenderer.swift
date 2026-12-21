import AppKit
import LyricsCore
import SwiftUI

/// `LyricsKu --snapshot <dir>`: renders fixed pill frames to PNG at 2x, on a flat dark and a flat white
/// background (the blur does not render off screen). Used by CI for design review.
@MainActor
enum SnapshotRenderer {
    /// Invented lines, as in Sofia's mockups ("Midnight Signal" by "Dummy Artist").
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
    }

    static var shots: [Shot] {
        var out: [Shot] = []
        // Soft roll from line 0 to line 1. `progress` is the eased roll value, so the slots can be
        // compared directly with the spec 6.2 table.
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

    /// Returns the process exit code.
    static func run(outputDirectory: String) -> Int32 {
        let dir = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var count = 0
            for background in backgrounds {
                for shot in shots {
                    let view = OverlayStack(chrome: shot.chrome, opacity: shot.frame.glassOpacity,
                                            actions: OverlayActions(), mode: .flat) {
                        PillContent(frame: shot.frame, glass: .flat)
                    }
                        .padding(.horizontal, 40)
                        .padding(.top, shot.chrome == .none ? 40 - OverlayPanel.chromeArea : 24)
                        .padding(.bottom, 40)
                        .background(background.color)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    guard let image = renderer.nsImage,
                          let tiff = image.tiffRepresentation,
                          let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
                    else {
                        FileHandle.standardError.write(Data("could not render \(shot.name)\n".utf8))
                        return 1
                    }
                    let url = dir.appendingPathComponent("\(background.name)-\(shot.name).png")
                    try png.write(to: url, options: .atomic)
                    count += 1
                }
            }
            print("snapshot: wrote \(count) PNGs to \(dir.path)")
            return 0
        } catch {
            FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
            return 1
        }
    }
}
