import Foundation

/// Parses KRÉTA local ISO-8601 date strings (with 0, 2, or 3 fractional second digits)
/// and formats dates/times using the active app locale and Europe/Budapest timezone.
/// Uses a thread-safe cached formatter pool and bounded parse memoization to avoid
/// allocating `DateFormatter` / `Calendar` instances during SwiftUI rendering and sorting.
public enum KretaDateParser {
    public static let budapestTimeZone = TimeZone(identifier: "Europe/Budapest") ?? .current

    public static let budapestCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2 // Monday
        calendar.timeZone = budapestTimeZone
        return calendar
    }()

    private static let pool = FormatterPool()

    private final class FormatterPool: @unchecked Sendable {
        private let lock = NSLock()
        private let posixLocale = Locale(identifier: "en_US_POSIX")
        private let timeZone = KretaDateParser.budapestTimeZone

        private let isoWithFractional: ISO8601DateFormatter
        private let isoStandard: ISO8601DateFormatter
        private let apiDateFormatter: DateFormatter

        private let fmtFractional3: DateFormatter
        private let fmtFractional2: DateFormatter
        private let fmtFractional1: DateFormatter
        private let fmtDateTime: DateFormatter
        private let fmtDateOnly: DateFormatter
        private let fmtDotSpaced: DateFormatter
        private let fmtDotCompact: DateFormatter
        private let allParseFormatters: [DateFormatter]

        private var parsedCache: [String: Date] = [:]
        private var localizedFormatters: [String: DateFormatter] = [:]

        init() {
            let isoFrac = ISO8601DateFormatter()
            isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            self.isoWithFractional = isoFrac

            let isoStd = ISO8601DateFormatter()
            isoStd.formatOptions = [.withInternetDateTime]
            self.isoStandard = isoStd

            func makePosix(_ format: String) -> DateFormatter {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.timeZone = KretaDateParser.budapestTimeZone
                df.dateFormat = format
                return df
            }

            self.apiDateFormatter = makePosix("yyyy-MM-dd")
            self.fmtFractional3 = makePosix("yyyy-MM-dd'T'HH:mm:ss.SSS")
            self.fmtFractional2 = makePosix("yyyy-MM-dd'T'HH:mm:ss.SS")
            self.fmtFractional1 = makePosix("yyyy-MM-dd'T'HH:mm:ss.S")
            self.fmtDateTime = makePosix("yyyy-MM-dd'T'HH:mm:ss")
            self.fmtDateOnly = makePosix("yyyy-MM-dd")
            self.fmtDotSpaced = makePosix("yyyy. MM. dd.")
            self.fmtDotCompact = makePosix("yyyy.MM.dd.")
            self.allParseFormatters = [
                fmtFractional3,
                fmtFractional2,
                fmtFractional1,
                fmtDateTime,
                fmtDateOnly,
                fmtDotSpaced,
                fmtDotCompact
            ]
        }

        func parse(_ trimmed: String) -> Date? {
            lock.lock()
            defer { lock.unlock() }

            if let cached = parsedCache[trimmed] {
                return cached
            }

            var resolved: Date?

            if trimmed.hasSuffix("Z") || trimmed.contains("+") {
                resolved = isoWithFractional.date(from: trimmed) ?? isoStandard.date(from: trimmed)
            }

            if resolved == nil {
                if trimmed.contains("T") {
                    if let dotIndex = trimmed.lastIndex(of: ".") {
                        let fracLen = trimmed.distance(from: trimmed.index(after: dotIndex), to: trimmed.endIndex)
                        switch fracLen {
                        case 3: resolved = fmtFractional3.date(from: trimmed)
                        case 2: resolved = fmtFractional2.date(from: trimmed)
                        case 1: resolved = fmtFractional1.date(from: trimmed)
                        default: break
                        }
                    } else {
                        resolved = fmtDateTime.date(from: trimmed)
                    }
                } else if trimmed.count == 10, trimmed.contains("-") {
                    resolved = fmtDateOnly.date(from: trimmed)
                } else if trimmed.contains(".") {
                    resolved = fmtDotSpaced.date(from: trimmed) ?? fmtDotCompact.date(from: trimmed)
                }
            }

            if resolved == nil {
                for formatter in allParseFormatters {
                    if let date = formatter.date(from: trimmed) {
                        resolved = date
                        break
                    }
                }
            }

            if let resolved {
                if parsedCache.count >= 2048 {
                    parsedCache.removeAll(keepingCapacity: true)
                }
                parsedCache[trimmed] = resolved
            }

            return resolved
        }

        func apiDateString(from date: Date) -> String {
            lock.lock()
            defer { lock.unlock() }
            return apiDateFormatter.string(from: date)
        }

        func format(
            _ date: Date,
            cacheKey: String,
            locale: Locale,
            configure: (DateFormatter) -> Void
        ) -> String {
            lock.lock()
            defer { lock.unlock() }

            let fullKey = "\(cacheKey)|\(locale.identifier)"
            let formatter: DateFormatter
            if let existing = localizedFormatters[fullKey] {
                formatter = existing
            } else {
                let df = DateFormatter()
                df.locale = locale
                df.timeZone = timeZone
                configure(df)
                localizedFormatters[fullKey] = df
                formatter = df
            }
            return formatter.string(from: date)
        }
    }

    public static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return pool.parse(raw)
    }

    public static func apiDateString(from date: Date) -> String {
        pool.apiDateString(from: date)
    }

    public static func timeString(from date: Date, locale: Locale) -> String {
        pool.format(date, cacheKey: "time", locale: locale) {
            $0.dateFormat = "HH:mm"
        }
    }

    public static func shortDateString(from date: Date, locale: Locale) -> String {
        pool.format(date, cacheKey: "shortDate", locale: locale) {
            $0.dateStyle = .medium
            $0.timeStyle = .none
        }
    }

    public static func shortDateTimeString(from date: Date, locale: Locale) -> String {
        pool.format(date, cacheKey: "shortDateTime", locale: locale) {
            $0.dateStyle = .medium
            $0.timeStyle = .short
        }
    }

    public static func editorialDateHeader(from date: Date, locale: Locale) -> String {
        pool.format(date, cacheKey: "editorialHeader", locale: locale) {
            $0.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        }
    }

    public static func weekRangeString(startingFrom monday: Date, locale: Locale) -> String {
        let friday = budapestCalendar.date(byAdding: .day, value: 4, to: monday) ?? monday
        let startStr = pool.format(monday, cacheKey: "weekRange", locale: locale) {
            $0.setLocalizedDateFormatFromTemplate("MMMd")
        }
        let endStr = pool.format(friday, cacheKey: "weekRange", locale: locale) {
            $0.setLocalizedDateFormatFromTemplate("MMMd")
        }
        return "\(startStr) – \(endStr)"
    }

    public static func weekdayShort(from date: Date, locale: Locale) -> String {
        pool.format(date, cacheKey: "weekdayShort", locale: locale) {
            $0.dateFormat = "EEE"
        }
    }

    public static func dayNumber(from date: Date) -> String {
        String(budapestCalendar.component(.day, from: date))
    }

    public static func mondayOfWeek(containing date: Date) -> Date {
        let comps = budapestCalendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return budapestCalendar.date(from: comps) ?? date
    }

    public static func weekDays(startingFrom monday: Date, count: Int = 5) -> [Date] {
        (0..<count).compactMap { budapestCalendar.date(byAdding: .day, value: $0, to: monday) }
    }

    public static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        budapestCalendar.isDate(lhs, inSameDayAs: rhs)
    }

    /// Calendar days from `now` to `target` (0 = today, 1 = tomorrow, negative = past).
    public static func calendarDays(from now: Date = Date(), to target: Date) -> Int {
        let start = budapestCalendar.startOfDay(for: now)
        let end = budapestCalendar.startOfDay(for: target)
        return budapestCalendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    public static func minutesBetween(from start: Date, to end: Date) -> Int {
        max(0, Int(ceil(end.timeIntervalSince(start) / 60.0)))
    }
}
