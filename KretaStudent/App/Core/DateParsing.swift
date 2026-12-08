import Foundation

/// Parses KRÉTA local ISO-8601 date strings (with 0, 2, or 3 fractional second digits)
/// and formats dates/times using the active app locale and Europe/Budapest timezone.
public enum KretaDateParser {
    public static let budapestTimeZone = TimeZone(identifier: "Europe/Budapest") ?? .current

    private static let isoFormats: [String] = [
        "yyyy-MM-dd'T'HH:mm:ss.SSS",
        "yyyy-MM-dd'T'HH:mm:ss.SS",
        "yyyy-MM-dd'T'HH:mm:ss.S",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd",
        "yyyy. MM. dd.",
        "yyyy.MM.dd."
    ]

    public static func parse(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        if raw.hasSuffix("Z") || raw.contains("+") {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: raw) { return date }
            iso.formatOptions = [.withInternetDateTime]
            if let date = iso.date(from: raw) { return date }
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = budapestTimeZone

        for format in isoFormats {
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) {
                return date
            }
        }
        return nil
    }

    public static func apiDateString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = budapestTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public static func timeString(from date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = budapestTimeZone
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    public static func shortDateString(from date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = budapestTimeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    public static func shortDateTimeString(from date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = budapestTimeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    public static func editorialDateHeader(from date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = budapestTimeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEEMMMd")
        return formatter.string(from: date)
    }

    public static func weekRangeString(startingFrom monday: Date, locale: Locale) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = budapestTimeZone
        let friday = calendar.date(byAdding: .day, value: 4, to: monday) ?? monday
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = budapestTimeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return "\(formatter.string(from: monday)) – \(formatter.string(from: friday))"
    }

    public static func weekdayShort(from date: Date, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = budapestTimeZone
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }

    public static func dayNumber(from date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = budapestTimeZone
        return String(calendar.component(.day, from: date))
    }

    public static func mondayOfWeek(containing date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2 // Monday
        calendar.timeZone = budapestTimeZone
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: comps) ?? date
    }

    public static func weekDays(startingFrom monday: Date, count: Int = 5) -> [Date] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = budapestTimeZone
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }
    }

    public static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = budapestTimeZone
        return calendar.isDate(lhs, inSameDayAs: rhs)
    }

    /// Calendar days from `now` to `target` (0 = today, 1 = tomorrow, negative = past).
    public static func calendarDays(from now: Date = Date(), to target: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = budapestTimeZone
        let start = calendar.startOfDay(for: now)
        let end = calendar.startOfDay(for: target)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    public static func minutesBetween(from start: Date, to end: Date) -> Int {
        max(0, Int(ceil(end.timeIntervalSince(start) / 60.0)))
    }
}
