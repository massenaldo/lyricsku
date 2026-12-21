import AppKit
import LyricsCore
import SwiftUI

/// Every overlay setting, kept in UserDefaults across relaunch (spec 8).
/// Sync offsets are per song and live in core's `OffsetStore`, not here.
struct Settings: Equatable {
    enum FontChoice: String, CaseIterable {
        case system, rounded, serif

        var title: String { rawValue.capitalized }
        var design: Font.Design {
            switch self {
            case .system: .default
            case .rounded: .rounded
            case .serif: .serif
            }
        }
        var nsDesign: NSFontDescriptor.SystemDesign {
            switch self {
            case .system: .default
            case .rounded: .rounded
            case .serif: .serif
            }
        }
    }

    enum Background: String, CaseIterable {
        case glass, shadowOnly

        var title: String { self == .glass ? "Glass pill" : "Shadow only" }
    }

    static let textSizeRange: ClosedRange<Double> = 22...56
    static let textSizeStep = 2.0
    static let glassOpacityRange: ClosedRange<Double> = 0...1

    var textSize: Double = ReelLayout.baseTextSize { didSet { textSize = Self.clampSize(textSize) } }
    var font: FontChoice = .system
    var theme: LyricTheme = .white
    var background: Background = .glass
    var glassOpacity: Double = 0.78 { didSet { glassOpacity = Self.clampOpacity(glassOpacity) } }
    /// Click-through, no hover strip.
    var isLocked = false
    /// The close button, "Show lyrics" and ⌃⌥⌘L turn this off and on.
    var showLyrics = true

    static func clampSize(_ v: Double) -> Double {
        min(max(v, textSizeRange.lowerBound), textSizeRange.upperBound)
    }

    static func clampOpacity(_ v: Double) -> Double {
        min(max(v, glassOpacityRange.lowerBound), glassOpacityRange.upperBound)
    }

    // MARK: Storage

    private enum Key {
        static let textSize = "textSize"
        static let font = "font"
        static let theme = "colour"
        static let background = "background"
        static let glassOpacity = "glassOpacity"
        static let locked = "lockedInPlace"
        static let showLyrics = "showLyrics"
    }

    static func load(from d: UserDefaults = .standard) -> Settings {
        var s = Settings()
        if let v = d.object(forKey: Key.textSize) as? Double { s.textSize = v }
        if let v = d.string(forKey: Key.font).flatMap(FontChoice.init(rawValue:)) { s.font = v }
        if let v = d.string(forKey: Key.theme).flatMap(LyricTheme.init(rawValue:)) { s.theme = v }
        if let v = d.string(forKey: Key.background).flatMap(Background.init(rawValue:)) { s.background = v }
        if let v = d.object(forKey: Key.glassOpacity) as? Double { s.glassOpacity = v }
        s.isLocked = d.bool(forKey: Key.locked)
        if let v = d.object(forKey: Key.showLyrics) as? Bool { s.showLyrics = v }
        return s
    }

    func save(to d: UserDefaults = .standard) {
        d.set(textSize, forKey: Key.textSize)
        d.set(font.rawValue, forKey: Key.font)
        d.set(theme.rawValue, forKey: Key.theme)
        d.set(background.rawValue, forKey: Key.background)
        d.set(glassOpacity, forKey: Key.glassOpacity)
        d.set(isLocked, forKey: Key.locked)
        d.set(showLyrics, forKey: Key.showLyrics)
    }
}

extension LyricTheme {
    var title: String { rawValue.capitalized }
    var color: Color { Color(red: sung.r, green: sung.g, blue: sung.b) }
}
