import AppKit
import Carbon.HIToolbox

/// Global shortcuts through Carbon `RegisterEventHotKey`, which needs no permission (spec section 7).
/// Defaults: Show/Hide lyrics ⌃⌥⌘L, Lock/Unlock ⌃⌥⌘K.
@MainActor
final class HotKeys {
    struct Shortcut: Sendable {
        var keyCode: UInt32
        var carbonModifiers: UInt32
        /// For the menu: the key and the Cocoa modifiers.
        var keyEquivalent: String
        var cocoaModifiers: NSEvent.ModifierFlags
    }

    nonisolated static let showHide = Shortcut(keyCode: UInt32(kVK_ANSI_L),
                                   carbonModifiers: UInt32(controlKey | optionKey | cmdKey),
                                   keyEquivalent: "l", cocoaModifiers: [.control, .option, .command])
    nonisolated static let lock = Shortcut(keyCode: UInt32(kVK_ANSI_K),
                               carbonModifiers: UInt32(controlKey | optionKey | cmdKey),
                               keyEquivalent: "k", cocoaModifiers: [.control, .option, .command])

    private static let signature: OSType = 0x4C59_524B // "LYRK"
    private var actions: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard err == noErr else { return err }
            let hotKeys = Unmanaged<HotKeys>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { hotKeys.fire(id.id) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        if status != noErr { Log.shared.error("hot key handler install failed status=\(status)") }
    }

    func register(_ shortcut: Shortcut, action: @escaping () -> Void) {
        let id = UInt32(actions.count + 1)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers,
                                         EventHotKeyID(signature: Self.signature, id: id),
                                         GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else {
            // Taken by another app: the menu items still work.
            Log.shared.error("hot key register failed key=\(shortcut.keyEquivalent) status=\(status)")
            return
        }
        refs.append(ref)
        actions[id] = action
    }

    private func fire(_ id: UInt32) {
        actions[id]?()
    }
}
