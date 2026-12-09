import Foundation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Shared App Group & Deep Links

public enum KretaWidgetConstants {
    public static let appGroupID = "group.hu.kretastudent.app"
    public static let snapshotStorageKey = "hu.kretastudent.widget.snapshot.v1"
    public static let snapshotFilename = "kreta_widget_snapshot_v1.json"
    public static let languageStorageKey = "hu.kretastudent.selectedLanguage"

    public static let timetableURL = URL(string: "kretastudent://timetable")!
    public static let gradesURL = URL(string: "kretastudent://grades")!
    public static let homeworkURL = URL(string: "kretastudent://homework")!
    public static let dashboardURL = URL(string: "kretastudent://dashboard")!

    /// Dynamically discovers the actual signed App Group ID from `embedded.mobileprovision`.
    /// When sideloaded (AltStore, SideStore, Sideloadly, Xcode free provisioning), Apple's signer
    /// rewrites `group.hu.kretastudent.app` to `group.hu.kretastudent.app.<TEAM_ID>` (or similar).
    /// Reading the embedded provisioning profile in both the app and widget extension ensures both
    /// processes always open the exact same shared App Group container.
    public static func resolveAppGroupID(bundle: Bundle = .main) -> String {
        if let profileURL = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: profileURL),
           let extracted = extractAppGroupID(fromMobileProvisionData: data) {
            return extracted
        }
        return appGroupID
    }

    public static func extractAppGroupID(fromMobileProvisionData data: Data) -> String? {
        guard let startMarker = "<plist".data(using: .ascii),
              let endMarker = "</plist>".data(using: .ascii),
              let startRange = data.range(of: startMarker),
              let endRange = data.range(of: endMarker, options: [], in: startRange.lowerBound..<data.endIndex) else {
            return nil
        }

        let plistData = data[startRange.lowerBound..<endRange.upperBound]
        guard let plist = try? PropertyListSerialization.propertyList(from: Data(plistData), options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return nil
        }

        let nonEmpty = groups
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if let preferred = nonEmpty.first(where: { $0.lowercased().contains("kretastudent") }) {
            return preferred
        }
        return nonEmpty.first
    }
}

// MARK: - Lightweight Shared Snapshot Models

public struct WidgetLesson: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let subject: String
    public let classroom: String?
    public let teacherName: String?
    public let periodNumber: Int?
    public let startDate: Date
    public let endDate: Date
    public let isCancelled: Bool
    public let isSubstituted: Bool
    public let hasExam: Bool
    public let hasHomework: Bool

    public init(
        id: Int,
        subject: String,
        classroom: String? = nil,
        teacherName: String? = nil,
        periodNumber: Int? = nil,
        startDate: Date,
        endDate: Date,
        isCancelled: Bool = false,
        isSubstituted: Bool = false,
        hasExam: Bool = false,
        hasHomework: Bool = false
    ) {
        self.id = id
        self.subject = subject
        self.classroom = classroom
        self.teacherName = teacherName
        self.periodNumber = periodNumber
        self.startDate = startDate
        self.endDate = endDate
        self.isCancelled = isCancelled
        self.isSubstituted = isSubstituted
        self.hasExam = hasExam
        self.hasHomework = hasHomework
    }

    public func isOngoing(at now: Date) -> Bool {
        !isCancelled && startDate <= now && now <= endDate
    }

    public func progress(at now: Date) -> Double {
        let total = endDate.timeIntervalSince(startDate)
        guard total > 0 else { return 0 }
        let elapsed = now.timeIntervalSince(startDate)
        return min(max(elapsed / total, 0), 1)
    }
}

public struct WidgetHomework: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let subject: String
    public let text: String
    public let deadline: Date?

    public init(id: String, subject: String, text: String, deadline: Date? = nil) {
        self.id = id
        self.subject = subject
        self.text = text
        self.deadline = deadline
    }
}

public struct WidgetExam: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let subject: String
    public let title: String
    public let date: Date?

    public init(id: String, subject: String, title: String, date: Date? = nil) {
        self.id = id
        self.subject = subject
        self.title = title
        self.date = date
    }
}

public struct WidgetGrade: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let subject: String
    public let badgeText: String
    public let numericValue: Double?
    public let weightPercent: Int?
    public let date: Date?

    public init(
        id: Int,
        subject: String,
        badgeText: String,
        numericValue: Double? = nil,
        weightPercent: Int? = nil,
        date: Date? = nil
    ) {
        self.id = id
        self.subject = subject
        self.badgeText = badgeText
        self.numericValue = numericValue
        self.weightPercent = weightPercent
        self.date = date
    }
}

public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public var studentFirstName: String
    public var instituteName: String
    public var languageCode: String
    public var overallAverage: Double?
    public var lessons: [WidgetLesson]
    public var upcomingHomework: [WidgetHomework]
    public var upcomingExams: [WidgetExam]
    public var recentGrades: [WidgetGrade]
    public var updatedAt: Date
    public var isDemoMode: Bool

    public init(
        studentFirstName: String = "",
        instituteName: String = "",
        languageCode: String = "hu",
        overallAverage: Double? = nil,
        lessons: [WidgetLesson] = [],
        upcomingHomework: [WidgetHomework] = [],
        upcomingExams: [WidgetExam] = [],
        recentGrades: [WidgetGrade] = [],
        updatedAt: Date = Date(),
        isDemoMode: Bool = false
    ) {
        self.studentFirstName = studentFirstName
        self.instituteName = instituteName
        self.languageCode = languageCode
        self.overallAverage = overallAverage
        self.lessons = lessons
        self.upcomingHomework = upcomingHomework
        self.upcomingExams = upcomingExams
        self.recentGrades = recentGrades
        self.updatedAt = updatedAt
        self.isDemoMode = isDemoMode
    }

    public static func previewSample(referenceDate: Date = Date(), languageCode: String = "hu") -> WidgetSnapshot {
        let cal = WidgetScheduleResolver.budapestCalendar
        let baseDay = cal.startOfDay(for: referenceDate)
        func at(_ hour: Int, _ minute: Int, dayOffset: Int = 0) -> Date {
            let day = cal.date(byAdding: .day, value: dayOffset, to: baseDay) ?? baseDay
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? referenceDate
        }

        return WidgetSnapshot(
            studentFirstName: "Anna",
            instituteName: "Minta Gimnázium",
            languageCode: languageCode,
            overallAverage: 4.65,
            lessons: [
                WidgetLesson(id: 1, subject: "Matematika", classroom: "204", teacherName: "Dr. Szabó Péter", periodNumber: 1, startDate: at(8, 0), endDate: at(8, 45), hasHomework: true),
                WidgetLesson(id: 2, subject: "Informatika", classroom: "Inf-2", teacherName: "Nagy Gábor", periodNumber: 2, startDate: at(8, 55), endDate: at(9, 40)),
                WidgetLesson(id: 3, subject: "Angol nyelv", classroom: "112", teacherName: "Tóth Eszter", periodNumber: 3, startDate: at(9, 55), endDate: at(10, 40), hasExam: true),
                WidgetLesson(id: 4, subject: "Történelem", classroom: "305", teacherName: "Horváth László", periodNumber: 4, startDate: at(10, 50), endDate: at(11, 35))
            ],
            upcomingHomework: [
                WidgetHomework(id: "hw1", subject: "Matematika", text: "142. oldal 4–8. feladatok", deadline: at(8, 0, dayOffset: 1)),
                WidgetHomework(id: "hw2", subject: "Angol nyelv", text: "Unit 5 Workbook p.34", deadline: at(9, 55, dayOffset: 2))
            ],
            upcomingExams: [
                WidgetExam(id: "ex1", subject: "Fizika", title: "Kinematika témazáró", date: at(10, 50, dayOffset: 3))
            ],
            recentGrades: [
                WidgetGrade(id: 1, subject: "Matematika", badgeText: "5", numericValue: 5, weightPercent: 200, date: referenceDate),
                WidgetGrade(id: 2, subject: "Informatika", badgeText: "5", numericValue: 5, weightPercent: 100, date: referenceDate),
                WidgetGrade(id: 3, subject: "Történelem", badgeText: "4", numericValue: 4, weightPercent: 100, date: referenceDate)
            ],
            updatedAt: referenceDate,
            isDemoMode: true
        )
    }
}

// MARK: - App Group Shared Persistence Store

public final class WidgetSnapshotStore: @unchecked Sendable {
    public static let shared = WidgetSnapshotStore()

    public let activeAppGroupID: String
    private let sharedDirectoryURL: URL?
    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let reloadTimelines: () -> Void

    public var isSharedAppGroupActive: Bool {
        sharedDirectoryURL != nil
    }

    public init(
        appGroupID: String? = nil,
        sharedDirectoryURL: URL? = nil,
        defaults: UserDefaults? = nil,
        reloadTimelines: (() -> Void)? = nil
    ) {
        let resolvedGroup = appGroupID ?? KretaWidgetConstants.resolveAppGroupID()
        self.activeAppGroupID = resolvedGroup

        if let sharedDirectoryURL {
            self.sharedDirectoryURL = sharedDirectoryURL
        } else if defaults != nil {
            // Isolated unit-test mode when caller injects a custom UserDefaults suite
            self.sharedDirectoryURL = nil
        } else {
            self.sharedDirectoryURL = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: resolvedGroup
            )
        }

        self.defaults = defaults ?? UserDefaults(suiteName: resolvedGroup) ?? .standard
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
        self.reloadTimelines = reloadTimelines ?? {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    public func load() -> WidgetSnapshot? {
        // Prefer file-backed snapshot in the shared App Group container to avoid cfprefsd
        // cross-process caching delays between the main app and the WidgetKit extension.
        if let fileURL = snapshotFileURL,
           let fileData = try? Data(contentsOf: fileURL),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: fileData) {
            return decoded
        }
        guard let data = defaults.data(forKey: KretaWidgetConstants.snapshotStorageKey) else {
            return nil
        }
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    public func save(_ snapshot: WidgetSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        if let fileURL = snapshotFileURL {
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: fileURL, options: [.atomic])
        }
        defaults.set(data, forKey: KretaWidgetConstants.snapshotStorageKey)
        reloadTimelines()
    }

    /// Updates specific fields of the existing snapshot (creating one if needed) and reloads widgets.
    public func mutate(_ transform: (inout WidgetSnapshot) -> Void) {
        var current = load() ?? WidgetSnapshot(languageCode: resolvedLanguageCode())
        transform(&current)
        current.updatedAt = Date()
        save(current)
    }

    public func updateLanguage(_ code: String) {
        defaults.set(code, forKey: KretaWidgetConstants.languageStorageKey)
        if var existing = load() {
            existing.languageCode = code
            save(existing)
        } else {
            reloadTimelines()
        }
    }

    public func clear() {
        if let fileURL = snapshotFileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
        defaults.removeObject(forKey: KretaWidgetConstants.snapshotStorageKey)
        reloadTimelines()
    }

    public func resolvedLanguageCode() -> String {
        if let existing = load(), existing.languageCode == "hu" || existing.languageCode == "en" {
            return existing.languageCode
        }
        if let saved = defaults.string(forKey: KretaWidgetConstants.languageStorageKey),
           saved == "hu" || saved == "en" {
            return saved
        }
        for lang in Locale.preferredLanguages {
            let lower = lang.lowercased()
            if lower.hasPrefix("hu") { return "hu" }
            if lower.hasPrefix("en") { return "en" }
        }
        return "hu"
    }

    private var snapshotFileURL: URL? {
        sharedDirectoryURL?.appendingPathComponent(KretaWidgetConstants.snapshotFilename, isDirectory: false)
    }
}

// MARK: - Smart Schedule & Bell-Time Timeline Resolver

public enum WidgetScheduleResolver {
    public static let budapestTimeZone = TimeZone(identifier: "Europe/Budapest") ?? .current

    public static let budapestCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2
        cal.timeZone = budapestTimeZone
        return cal
    }()

    public static func currentLesson(in lessons: [WidgetLesson], at now: Date) -> WidgetLesson? {
        lessons.first { $0.isOngoing(at: now) }
    }

    public static func nextLesson(in lessons: [WidgetLesson], at now: Date) -> WidgetLesson? {
        lessons
            .filter { !$0.isCancelled && $0.startDate > now }
            .sorted { $0.startDate < $1.startDate }
            .first
    }

    public static func lessonsForDay(in lessons: [WidgetLesson], matching date: Date) -> [WidgetLesson] {
        lessons
            .filter { budapestCalendar.isDate($0.startDate, inSameDayAs: date) }
            .sorted { $0.startDate < $1.startDate }
    }

    /// Returns today's lessons if any exist on `now`'s calendar day, otherwise the next upcoming day's lessons.
    public static func spotlightDayLessons(in lessons: [WidgetLesson], at now: Date) -> (lessons: [WidgetLesson], isToday: Bool) {
        let today = lessonsForDay(in: lessons, matching: now)
        if !today.isEmpty {
            return (today, true)
        }
        if let upcoming = lessons.filter({ $0.startDate > now }).sorted(by: { $0.startDate < $1.startDate }).first {
            return (lessonsForDay(in: lessons, matching: upcoming.startDate), false)
        }
        return ([], true)
    }

    /// Generates exact WidgetKit timeline refresh dates aligned to bell times (every lesson start/end)
    /// plus 5-minute progress ticks during ongoing classes so the widget stays accurate without network calls.
    public static func timelineDates(for lessons: [WidgetLesson], startingAt now: Date) -> [Date] {
        var dates: Set<Date> = [now]
        let horizon = budapestCalendar.date(byAdding: .hour, value: 18, to: now) ?? now.addingTimeInterval(18 * 3600)

        for lesson in lessons where !lesson.isCancelled {
            if lesson.startDate > now && lesson.startDate <= horizon {
                dates.insert(lesson.startDate)
            }
            if lesson.endDate > now && lesson.endDate <= horizon {
                dates.insert(lesson.endDate.addingTimeInterval(1))
            }
            // Add 5-minute progress bar ticks for the currently active or imminent lesson
            if lesson.endDate > now && lesson.startDate <= now.addingTimeInterval(3600) {
                var tick = max(now.addingTimeInterval(300), lesson.startDate.addingTimeInterval(300))
                while tick < lesson.endDate && dates.count < 36 {
                    dates.insert(tick)
                    tick = tick.addingTimeInterval(300)
                }
            }
        }

        let sorted = dates.sorted()
        return Array(sorted.prefix(40))
    }

    public static func timeString(_ date: Date) -> String {
        let comps = budapestCalendar.dateComponents([.hour, .minute], from: date)
        let h = comps.hour ?? 0
        let m = comps.minute ?? 0
        return String(format: "%02d:%02d", h, m)
    }

    public static func daysUntil(_ target: Date, from now: Date) -> Int {
        let start = budapestCalendar.startOfDay(for: now)
        let end = budapestCalendar.startOfDay(for: target)
        return budapestCalendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    public static func minutesBetween(_ start: Date, _ end: Date) -> Int {
        max(0, Int(ceil(end.timeIntervalSince(start) / 60.0)))
    }
}

// MARK: - Bilingual Widget Copy (HU / EN)

public enum WidgetCopy {
    public static func isEnglish(_ code: String) -> Bool {
        code.lowercased().hasPrefix("en")
    }

    public static func liveNow(_ code: String) -> String { isEnglish(code) ? "NOW" : "MOST" }
    public static func nextUp(_ code: String) -> String { isEnglish(code) ? "NEXT" : "KÖVETKEZŐ" }
    public static func todaySchedule(_ code: String) -> String { isEnglish(code) ? "TODAY'S SCHEDULE" : "MAI ÓRAREND" }
    public static func upcomingSchedule(_ code: String) -> String { isEnglish(code) ? "NEXT SCHOOL DAY" : "KÖVETKEZŐ TANÍTÁSI NAP" }
    public static func noMoreLessons(_ code: String) -> String { isEnglish(code) ? "No more lessons" : "Nincs több óra" }
    public static func openAppToSync(_ code: String) -> String { isEnglish(code) ? "Open KRÉTA Student to sync" : "Nyisd meg a KRÉTA Student appot" }
    public static func averageLabel(_ code: String) -> String { isEnglish(code) ? "AVERAGE" : "ÁTLAG" }
    public static func recentGrades(_ code: String) -> String { isEnglish(code) ? "Recent grades" : "Legutóbbi jegyek" }
    public static func homeworkTitle(_ code: String) -> String { isEnglish(code) ? "HOMEWORK & EXAMS" : "HÁZIK ÉS DOLGOZATOK" }
    public static func allCaughtUp(_ code: String) -> String { isEnglish(code) ? "All caught up!" : "Minden kész!" }
    public static func examBadge(_ code: String) -> String { isEnglish(code) ? "Exam" : "Dolgozat" }
    public static func homeworkShort(_ code: String, count: Int) -> String {
        isEnglish(code) ? "\(count) pending" : "\(count) házi"
    }

    public static func minutesLeft(_ code: String, _ mins: Int) -> String {
        isEnglish(code) ? "\(mins)m left" : "\(mins) perc van hátra"
    }

    public static func startsIn(_ code: String, _ mins: Int) -> String {
        isEnglish(code) ? "In \(mins)m" : "\(mins) perc múlva"
    }

    public static func countdownBadge(_ code: String, days: Int) -> String {
        if days < 0 { return isEnglish(code) ? "Overdue" : "Lejárt" }
        if days == 0 { return isEnglish(code) ? "Today" : "Ma" }
        if days == 1 { return isEnglish(code) ? "Tomorrow" : "Holnap" }
        return isEnglish(code) ? "\(days)d" : "\(days) nap"
    }
}

// MARK: - Unified Visual Palette (Matches AppTheme)

public enum WidgetPalette {
    public static func gradeColor(for value: Double?) -> Color {
        guard let value else { return .secondary }
        switch value {
        case 4.5...: return Color(red: 0.16, green: 0.68, blue: 0.38)
        case 3.5..<4.5: return Color(red: 0.15, green: 0.48, blue: 0.92)
        case 2.5..<3.5: return Color(red: 0.92, green: 0.56, blue: 0.12)
        default: return Color(red: 0.88, green: 0.26, blue: 0.26)
        }
    }

    public static func subjectAccent(for subjectName: String) -> Color {
        let lower = subjectName.lowercased()
        if lower.contains("matemat") { return Color(red: 0.18, green: 0.46, blue: 0.92) }
        if lower.contains("informat") || lower.contains("program") { return Color(red: 0.38, green: 0.34, blue: 0.88) }
        if lower.contains("történ") || lower.contains("histor") { return Color(red: 0.78, green: 0.44, blue: 0.22) }
        if lower.contains("angol") || lower.contains("német") || lower.contains("nyelv") { return Color(red: 0.12, green: 0.62, blue: 0.64) }
        if lower.contains("magyar") || lower.contains("irodal") { return Color(red: 0.82, green: 0.30, blue: 0.44) }
        if lower.contains("fizik") || lower.contains("kémia") { return Color(red: 0.54, green: 0.32, blue: 0.82) }
        if lower.contains("biol") || lower.contains("földrajz") { return Color(red: 0.18, green: 0.64, blue: 0.42) }
        if lower.contains("testnev") { return Color(red: 0.90, green: 0.50, blue: 0.16) }

        let palette: [Color] = [
            Color(red: 0.18, green: 0.46, blue: 0.92),
            Color(red: 0.38, green: 0.34, blue: 0.88),
            Color(red: 0.12, green: 0.62, blue: 0.64),
            Color(red: 0.18, green: 0.64, blue: 0.42),
            Color(red: 0.54, green: 0.32, blue: 0.82),
            Color(red: 0.82, green: 0.30, blue: 0.44),
            Color(red: 0.78, green: 0.44, blue: 0.22)
        ]
        let hash = abs(subjectName.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) })
        return palette[hash % palette.count]
    }
}
