import AppKit
import LyricsCore

/// Saves the dragged spot as `{displayUUID, anchorX, anchorY}` in UserDefaults (spec section 7), and maps
/// screens to their display UUIDs.
struct PositionStore {
    static let key = "overlayPosition"
    var defaults: UserDefaults = .standard

    func load() -> SavedAnchor? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? JSONDecoder().decode(SavedAnchor.self, from: data)
    }

    func save(_ anchor: SavedAnchor?) {
        if let anchor, let data = try? JSONEncoder().encode(anchor) {
            defaults.set(data, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }

    /// `CGDisplayCreateUUIDFromDisplayID`, as a string. Stable across reboots and display rearranging.
    static func uuid(of screen: NSScreen) -> String? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func screen(withUUID uuid: String) -> NSScreen? {
        NSScreen.screens.first { Self.uuid(of: $0) == uuid }
    }

    /// The screen that contains `point`, or the nearest one.
    static func screen(containing point: NSPoint) -> NSScreen? {
        if let hit = NSScreen.screens.first(where: { $0.frame.contains(point) }) { return hit }
        return NSScreen.screens.min { distance(point, $0.frame) < distance(point, $1.frame) }
    }

    private static func distance(_ p: NSPoint, _ r: NSRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return dx * dx + dy * dy
    }
}

extension ScreenRect {
    init(_ r: NSRect) {
        self.init(x: r.origin.x, y: r.origin.y, width: r.size.width, height: r.size.height)
    }
}

extension ScreenPoint {
    init(_ p: NSPoint) {
        self.init(x: p.x, y: p.y)
    }

    var cgPoint: NSPoint { NSPoint(x: x, y: y) }
}
