import Foundation

/// Where the pill sits (spec section 7). All in Cocoa screen coordinates (origin bottom-left).
/// The anchor is the bottom-centre point of the pill.
public enum OverlayPlacement {
    /// Pill bottom above the bottom of the visible frame (above the Dock).
    public static let defaultBottomOffset: Double = 132
    /// In full screen, the pill bottom is lifted to at least this fraction of the screen height.
    public static let fullScreenLiftFraction: Double = 0.25

    public static func defaultAnchor(visibleFrame: ScreenRect) -> ScreenPoint {
        ScreenPoint(x: visibleFrame.midX, y: visibleFrame.minY + defaultBottomOffset)
    }

    /// Keeps the whole pill (`pillSize`, plus `extraTop` above it for the hover strip) inside `frame`.
    public static func clamp(anchor: ScreenPoint, pillSize: ScreenSize, extraTop: Double = 0, in frame: ScreenRect) -> ScreenPoint {
        let half = pillSize.width / 2
        let minX = frame.minX + half, maxX = frame.maxX - half
        let minY = frame.minY, maxY = frame.maxY - pillSize.height - extraTop
        return ScreenPoint(
            x: minX <= maxX ? min(max(anchor.x, minX), maxX) : frame.midX,
            y: minY <= maxY ? min(max(anchor.y, minY), maxY) : frame.minY
        )
    }

    /// In full screen: if the pill bottom is below 25% of the screen height, lift it to 25% (same x).
    public static func lifted(anchor: ScreenPoint, screenFrame: ScreenRect) -> ScreenPoint {
        let floor = screenFrame.minY + screenFrame.height * fullScreenLiftFraction
        return anchor.y < floor ? ScreenPoint(x: anchor.x, y: floor) : anchor
    }
}

/// What gets saved after a drag: `{displayUUID, anchorX, anchorY}`.
public struct SavedAnchor: Codable, Equatable, Sendable {
    public var displayUUID: String
    public var anchorX: Double
    public var anchorY: Double

    public init(displayUUID: String, anchorX: Double, anchorY: Double) {
        self.displayUUID = displayUUID
        self.anchorX = anchorX
        self.anchorY = anchorY
    }

    public var point: ScreenPoint { ScreenPoint(x: anchorX, y: anchorY) }
}

/// The pill's resting anchor and its shown anchor. Full screen only changes the shown anchor; only a
/// drag (or "Move to default position") changes what is saved.
public struct OverlayPosition: Equatable, Sendable {
    /// The dragged spot, or nil for the default spot.
    public private(set) var saved: SavedAnchor?
    public private(set) var isLifted = false

    public init(saved: SavedAnchor? = nil) {
        self.saved = saved
    }

    /// The resting anchor on the screen with `displayUUID`: the saved one if it is for that display
    /// (clamped), else the default spot.
    public func restingAnchor(displayUUID: String, screenFrame: ScreenRect, visibleFrame: ScreenRect,
                              pillSize: ScreenSize, extraTop: Double = 0) -> ScreenPoint {
        if let saved, saved.displayUUID == displayUUID {
            return OverlayPlacement.clamp(anchor: saved.point, pillSize: pillSize, extraTop: extraTop, in: screenFrame)
        }
        return OverlayPlacement.defaultAnchor(visibleFrame: visibleFrame)
    }

    /// The anchor to show: the resting anchor, lifted while full screen.
    public mutating func shownAnchor(resting: ScreenPoint, fullScreen: Bool, screenFrame: ScreenRect) -> ScreenPoint {
        guard fullScreen else {
            isLifted = false
            return resting
        }
        let lifted = OverlayPlacement.lifted(anchor: resting, screenFrame: screenFrame)
        isLifted = lifted != resting
        return lifted
    }

    /// Mouse up after a drag: the owner chose this spot, so it is saved (even if it was lifted before).
    public mutating func dragEnded(at anchor: ScreenPoint, displayUUID: String) -> SavedAnchor {
        let s = SavedAnchor(displayUUID: displayUUID, anchorX: anchor.x, anchorY: anchor.y)
        saved = s
        isLifted = false
        return s
    }

    public mutating func resetToDefault() {
        saved = nil
        isLifted = false
    }
}
