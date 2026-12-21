import Carbon
import Foundation
import LyricsCore

/// Checks whether LyricsKu may send Apple Events to Chrome, without showing a prompt (spec 3.1 step 2).
/// Call it only while Chrome is running, from the reader thread (it can block briefly).
enum AutomationPermission {
    static func check(bundleID: String) -> ChromeErrorClassifier.Permission {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let desc = target.aeDesc else { return .unknown(-1) }
        let status = AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false)
        return ChromeErrorClassifier.permission(fromStatus: Int(status))
    }
}
