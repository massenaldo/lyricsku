import Foundation

/// An AppleScript error: the OSA error number and message.
struct AppleScriptError: Error {
    var number: Int?
    var message: String
}

/// Runs AppleScript source. Behind a protocol so a hand-built `NSAppleEventDescriptor.sendEvent`
/// transport can replace it in this one file if NSAppleScript turns out unstable (spec 3.2).
protocol AppleEventTransport: AnyObject {
    func run(_ source: String) throws -> NSAppleEventDescriptor
}

/// NSAppleScript transport. Use only from the one reader thread. Each script is compiled once.
final class NSAppleScriptTransport: AppleEventTransport {
    private var compiled: [String: NSAppleScript] = [:]

    func run(_ source: String) throws -> NSAppleEventDescriptor {
        let script: NSAppleScript
        if let cached = compiled[source] {
            script = cached
        } else {
            guard let fresh = NSAppleScript(source: source) else {
                throw AppleScriptError(number: nil, message: "could not create script")
            }
            var compileError: NSDictionary?
            guard fresh.compileAndReturnError(&compileError) else {
                throw Self.error(from: compileError)
            }
            // Bound the cache: one entry per tab id pair plus the tab list.
            if compiled.count > 32 { compiled.removeAll() }
            compiled[source] = fresh
            script = fresh
        }
        var runError: NSDictionary?
        let result = script.executeAndReturnError(&runError)
        if let runError {
            throw Self.error(from: runError)
        }
        return result
    }

    private static func error(from info: NSDictionary?) -> AppleScriptError {
        AppleScriptError(
            number: info?[NSAppleScript.errorNumber] as? Int,
            message: info?[NSAppleScript.errorMessage] as? String ?? "unknown AppleScript error"
        )
    }
}
