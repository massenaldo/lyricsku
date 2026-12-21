import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// Menu-bar only, even when run outside the .app bundle (Info.plist also sets LSUIElement).
app.setActivationPolicy(.accessory)
app.run()
