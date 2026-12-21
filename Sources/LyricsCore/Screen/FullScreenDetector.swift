import Foundation

/// One on-screen window, as `CGWindowListCopyWindowInfo` reports it. Only bounds, layer and owner PID:
/// those need no Screen Recording permission (window names would).
public struct WindowInfo: Equatable, Sendable {
    public var ownerPID: Int32
    public var layer: Int
    /// Global coordinates with the origin at the top-left of the main display (CoreGraphics space).
    public var bounds: ScreenRect

    public init(ownerPID: Int32, layer: Int, bounds: ScreenRect) {
        self.ownerPID = ownerPID
        self.layer = layer
        self.bounds = bounds
    }
}

/// Is the frontmost app full screen on the pill's display? (spec section 7, "Full-screen move-up").
public enum FullScreenDetector {
    /// Bounds may differ from the screen frame by rounding.
    public static let tolerance: Double = 1

    /// Full screen = the frontmost app owns a layer-0 window whose bounds equal the full frame of the
    /// screen the pill is on (`screenFrame`, in the same top-left CoreGraphics space as the windows).
    /// A maximised window is not full screen: it stops below the menu bar.
    public static func isFullScreen(windows: [WindowInfo], frontmostPID: Int32?, screenFrame: ScreenRect) -> Bool {
        guard let pid = frontmostPID, !screenFrame.isEmpty else { return false }
        return windows.contains { window in
            window.ownerPID == pid && window.layer == 0 && matches(window.bounds, screenFrame)
        }
    }

    static func matches(_ a: ScreenRect, _ b: ScreenRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }

    /// Reads the dictionaries `CGWindowListCopyWindowInfo` returns. Entries without a PID, layer or
    /// bounds are skipped. Keys are spelled out, so core does not import CoreGraphics.
    public static func windows(fromWindowList list: [[String: Any]]) -> [WindowInfo] {
        list.compactMap { entry in
            guard let pid = number(entry["kCGWindowOwnerPID"]),
                  let layer = number(entry["kCGWindowLayer"]),
                  let b = entry["kCGWindowBounds"] as? [String: Any],
                  let x = number(b["X"]), let y = number(b["Y"]),
                  let w = number(b["Width"]), let h = number(b["Height"])
            else { return nil }
            return WindowInfo(ownerPID: Int32(pid), layer: Int(layer),
                              bounds: ScreenRect(x: x, y: y, width: w, height: h))
        }
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let n as NSNumber: return n.doubleValue
        case let d as Double: return d
        case let i as Int: return Double(i)
        default: return nil
        }
    }

    /// Converts a Cocoa screen frame (origin bottom-left of the main display) to CoreGraphics space.
    public static func coreGraphicsFrame(of cocoaFrame: ScreenRect, mainScreenHeight: Double) -> ScreenRect {
        ScreenRect(x: cocoaFrame.minX, y: mainScreenHeight - cocoaFrame.maxY,
               width: cocoaFrame.width, height: cocoaFrame.height)
    }
}
