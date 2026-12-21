import Foundation

/// App-wide constants that both the app and the tests rely on.
public enum LyricsKuInfo {
    /// Fallback version, used when no bundle version is available (tests, `swift run`).
    /// Keep in step with `CFBundleShortVersionString` in `packaging/Info.plist`.
    public static let version = "0.0.1"

    public static let projectURL = "https://github.com/massenaldo/lyricsku"

    /// User-Agent sent to LRCLIB (spec section 4). No email and no personal data.
    public static func userAgent(version: String = version) -> String {
        "LyricsKu/\(version) (\(projectURL))"
    }
}
