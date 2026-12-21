import Foundation

/// When to try LRCLIB again after it could not be reached (spec 4).
public enum RetryPolicy {
    public static let interval: TimeInterval = 30

    /// 30 s after `now`, or later if the server's `Retry-After` asks for longer.
    public static func nextRetry(after now: Date, retryAfter: TimeInterval? = nil) -> Date {
        now.addingTimeInterval(max(interval, retryAfter ?? 0))
    }

    /// Parses a `Retry-After` header: delta seconds or an HTTP date. Returns seconds from `now`.
    public static func parseRetryAfter(_ value: String?, now: Date) -> TimeInterval? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if let seconds = TimeInterval(value), seconds >= 0 {
            return seconds
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let date = formatter.date(from: value) else { return nil }
        return max(0, date.timeIntervalSince(now))
    }
}
