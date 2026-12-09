import Foundation

/// `DateFormatter` is slow to create (it loads locale and calendar data), and the clocks, lists and widgets
/// format dates many times a second. This keeps one formatter per pattern, locale and time zone.
/// Formatting with a shared `DateFormatter` is thread-safe; the lock only guards the dictionary.
public final class DateFormats: @unchecked Sendable {
    public static let shared = DateFormats()
    public static let spanish = Locale(identifier: "es_ES")

    private let lock = NSLock()
    private var cache: [String: DateFormatter] = [:]

    public func formatter(_ pattern: String, locale: Locale = DateFormats.spanish, timeZone: TimeZone? = nil) -> DateFormatter {
        let key = pattern + "|" + locale.identifier + "|" + (timeZone?.identifier ?? "")
        lock.lock(); defer { lock.unlock() }
        if let f = cache[key] { return f }
        let f = DateFormatter()
        f.locale = locale
        f.dateFormat = pattern
        if let timeZone { f.timeZone = timeZone }
        if cache.count > 64 { cache.removeAll() }
        cache[key] = f
        return f
    }

    public static func string(_ date: Date, _ pattern: String, locale: Locale = spanish, timeZone: TimeZone? = nil) -> String {
        shared.formatter(pattern, locale: locale, timeZone: timeZone).string(from: date)
    }

    public static func date(_ text: String, _ pattern: String, locale: Locale = Locale(identifier: "en_US_POSIX")) -> Date? {
        shared.formatter(pattern, locale: locale).date(from: text)
    }
}
