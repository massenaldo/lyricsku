import Foundation

/// Turns an AppleScript / Apple Event error into a reader status (spec 3.3). Pure.
public enum ChromeErrorClassifier {
    public static let notPermitted = -1743          // errAEEventNotPermitted
    public static let wouldRequireConsent = -1744   // errAEEventWouldRequireUserConsent
    public static let timedOut = -1712              // errAETimeout
    public static let procNotFound = -600
    public static let connectionInvalid = -609

    public static func classify(number: Int?, message: String) -> ReaderStatus {
        if isJavaScriptOff(message) { return .javascriptOff }
        switch number {
        case notPermitted, wouldRequireConsent: return .automationDenied
        default: return .transientError
        }
    }

    /// The permission check before the first call (`AEDeterminePermissionToAutomateTarget`).
    public enum Permission: Equatable, Sendable {
        case allowed
        /// Not asked yet: the first real call shows the system prompt once.
        case notDetermined
        case denied
        /// Chrome is not running (-600).
        case targetNotRunning
        case unknown(Int)
    }

    public static func permission(fromStatus status: Int) -> Permission {
        switch status {
        case 0: .allowed
        case wouldRequireConsent: .notDetermined
        case notPermitted: .denied
        case procNotFound: .targetNotRunning
        default: .unknown(status)
        }
    }

    /// "Allow JavaScript from Apple Events" / "Executing JavaScript through AppleScript is turned off".
    static func isJavaScriptOff(_ message: String) -> Bool {
        let m = message.lowercased()
        guard m.contains("javascript") else { return false }
        return m.contains("apple events") || (m.contains("applescript") && m.contains("turned off"))
    }
}
