import AppKit
import LyricsCore
import SwiftUI

/// Everything one frame of the pill needs. Built by `PillView` live, or by the snapshot renderer.
struct PillFrame {
    var lines: [LyricLine]
    var currentIndex: Int?
    /// The transition into `currentIndex`.
    var fromIndex: Int?
    var kind: TransitionKind = .roll
    /// Raw time fraction 0...1 of the transition (1 = settled).
    var progress: Double = 1
    /// Use `progress` as the already-eased roll value (snapshots compare against the spec table).
    var progressIsEased = false
    var currentFill: Double = 0
    var hoverAmount: Double = 0
    var textSize: Double = 30
    var theme: LyricTheme = .white
    var font: Settings.FontChoice = .system
    var background: Settings.Background = .glass
    var glassOpacity: Double = 0.78
    var maxPillWidth: CGFloat = 820
}

/// The glass pill with the reel (spec 6.1, 6.2). Pure drawing of a `PillFrame`.
struct PillContent: View {
    let frame: PillFrame
    var glass: GlassBackground.Mode = .blur

    var body: some View {
        let unit = frame.textSize / ReelLayout.baseTextSize
        let height = ReelLayout.pillHeight(hoverAmount: frame.hoverAmount, size: frame.textSize)
        let width = pillWidth()
        let maxLine = max(40, width - 60 * unit)

        ZStack {
            if frame.background == .glass {
                GlassBackground(cornerRadius: 18 * unit, opacity: frame.glassOpacity, mode: glass)
            }
            if frame.kind == .crossfade, frame.progress < 1 {
                reel(current: frame.fromIndex, rollProgress: 1, height: height, maxLine: maxLine)
                    .opacity(1 - frame.progress)
                reel(current: frame.currentIndex, rollProgress: 1, height: height, maxLine: maxLine)
                    .opacity(frame.progress)
            } else {
                reel(current: frame.currentIndex, rollProgress: rollProgress, height: height, maxLine: maxLine)
            }
        }
        .frame(width: width, height: height)
    }

    private var rollProgress: Double {
        guard frame.kind == .roll, frame.progress < 1 else { return 1 }
        return frame.progressIsEased ? frame.progress : SoftRoll.eased(frame.progress)
    }

    private func reel(current: Int?, rollProgress: Double, height: Double, maxLine: CGFloat) -> some View {
        let rows = ReelLayout.rows(
            lines: frame.lines,
            currentIndex: current,
            rollProgress: rollProgress,
            hoverAmount: frame.hoverAmount,
            size: frame.textSize,
            currentFill: current == frame.currentIndex ? frame.currentFill : 1,
            theme: frame.theme
        )
        return ReelView(rows: rows, lines: frame.lines, textSize: frame.textSize,
                        maxLineWidth: maxLine, height: height, design: frame.font.nsDesign,
                        shadowOnly: frame.background == .shadowOnly)
    }

    /// `max(current at 30 pt semibold, next at 18 pt) + 60`, eased between the old and new line
    /// during a transition, capped at `maxPillWidth` (spec 6.1).
    private func pillWidth() -> CGFloat {
        let target = PillMetrics.width(lines: frame.lines, current: frame.currentIndex,
                                       textSize: frame.textSize, maxWidth: frame.maxPillWidth,
                                       design: frame.font.nsDesign)
        guard frame.progress < 1, frame.fromIndex != frame.currentIndex else { return target }
        let from = PillMetrics.width(lines: frame.lines, current: frame.fromIndex,
                                     textSize: frame.textSize, maxWidth: frame.maxPillWidth,
                                     design: frame.font.nsDesign)
        let t = frame.kind == .roll ? rollProgress : frame.progress
        return from + (target - from) * t
    }
}

/// Text measuring for the pill width. Needs AppKit fonts, so it lives in the app target.
enum PillMetrics {
    static func width(lines: [LyricLine], current: Int?, textSize: Double, maxWidth: CGFloat,
                      design: NSFontDescriptor.SystemDesign = .default) -> CGFloat {
        let unit = textSize / ReelLayout.baseTextSize
        func text(_ i: Int?) -> String {
            guard let i, i >= 0, i < lines.count else { return ReelView.breakText }
            return lines[i].isBreak ? ReelView.breakText : lines[i].text
        }
        let currentText = text(current ?? -1)
        let nextIndex = (current ?? -1) + 1
        let nextText = nextIndex < lines.count ? text(nextIndex) : ""
        let currentWidth = measure(currentText, size: textSize, weight: .semibold, design: design)
        let nextWidth = nextText.isEmpty ? 0 : measure(nextText, size: textSize * 0.6, weight: .regular, design: design)
        return min(maxWidth, max(currentWidth, nextWidth) + 60 * unit)
    }

    /// Main thread only. Small cache, so a 60 fps frame does not re-measure the same lines.
    private static var cache: [String: CGFloat] = [:]

    static func measure(_ text: String, size: Double, weight: NSFont.Weight,
                        design: NSFontDescriptor.SystemDesign = .default) -> CGFloat {
        let key = "\(size)|\(weight.rawValue)|\(design.rawValue)|\(text)"
        if let hit = cache[key] { return hit }
        let font = ReelView.nsFont(size: size, weight: weight, design: design)
        let width = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        if cache.count > 256 { cache.removeAll() }
        cache[key] = width
        return width
    }

    /// `min(820 × size/30, screen width − 80)`.
    static func maxPillWidth(textSize: Double, screenWidth: CGFloat) -> CGFloat {
        min(820 * textSize / ReelLayout.baseTextSize, screenWidth - 80)
    }
}

/// Tracks which line is shown and the running transition. A plain class, changed during drawing,
/// so it never triggers extra SwiftUI updates.
final class ReelAnimator {
    private(set) var shown: Int?
    private var from: Int?
    private var kind: TransitionKind = .roll
    private var start: Double = 0
    private var initialised = false
    private var timelineID: Int = -1

    /// Returns the frame fields for `target` at `now` (monotonic seconds).
    func step(target: Int?, now: Double, timelineID: Int, animate: Bool, reduceMotion: Bool)
        -> (current: Int?, from: Int?, kind: TransitionKind, progress: Double) {
        if !initialised || timelineID != self.timelineID {
            initialised = true
            self.timelineID = timelineID
            shown = target
            from = target
            start = now - 1
        } else if target != shown {
            from = shown
            kind = TransitionKind.between(shown, target, reduceMotion: reduceMotion)
            start = animate ? now : now - 1
            shown = target
        }
        let progress = min(1, max(0, (now - start) / kind.duration))
        return (shown, from, kind, progress)
    }
}

/// The live pill: draws at up to 60 fps only while playing (or for the 250 ms hover grow/shrink);
/// nothing redraws while paused or hidden.
struct PillView: View {
    @ObservedObject var model: AppModel
    private var animator: ReelAnimator { model.reelAnimator }

    var body: some View {
        if let lyrics = model.display {
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !model.isPlaying && !model.isHoverAnimating)) { _ in
                PillContent(frame: frame(for: lyrics))
            }
        }
    }

    private func frame(for lyrics: AppModel.Display) -> PillFrame {
        let now = ProcessInfo.processInfo.systemUptime
        let position = model.position(at: now)
        let target = lyrics.timeline.index(at: position)
        let step = animator.step(target: target, now: now, timelineID: lyrics.id,
                                 animate: model.isPlaying, reduceMotion: model.reduceMotion)
        let fill = FillTiming.currentFill(in: lyrics.timeline, position: position, duration: lyrics.duration)
        return PillFrame(
            lines: lyrics.timeline.lines,
            currentIndex: step.current,
            fromIndex: step.from,
            kind: step.kind,
            progress: step.progress,
            currentFill: fill,
            hoverAmount: model.hoverAmount(at: now),
            textSize: model.textSize,
            theme: model.settings.theme,
            font: model.settings.font,
            background: model.settings.background,
            glassOpacity: model.glassOpacity,
            maxPillWidth: model.maxPillWidth
        )
    }
}
