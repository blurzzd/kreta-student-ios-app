import Foundation
import Security
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Shared App Group & Deep Links

public enum KretaWidgetConstants {
    public static let appGroupID = "group.hu.kretastudent.app"
    public static let snapshotStorageKey = "hu.kretastudent.widget.snapshot.v1"
    public static let snapshotFilename = "kreta_widget_snapshot_v1.json"
    public static let keychainService = "hu.kretastudent.widget.snapshot.shared"
    public static let keychainAccount = "widget_snapshot_v1"
    public static let languageStorageKey = "hu.kretastudent.selectedLanguage"

    public static let timetableURL = URL(string: "kretastudent://timetable")!
    public static let gradesURL = URL(string: "kretastudent://grades")!
    public static let homeworkURL = URL(string: "kretastudent://homework")!
    public static let dashboardURL = URL(string: "kretastudent://dashboard")!

    /// Dynamically discovers the actual signed App Group ID from `embedded.mobileprovision`
    /// (checking both `Bundle.main` and, when running inside a `.appex` widget extension, the parent `.app` bundle).
    /// Prefers the first candidate whose shared container URL is actually accessible on device.
    public static func resolveAppGroupID(bundle: Bundle = .main) -> String {
        let candidates = candidateAppGroupIDs(bundle: bundle)
        for candidate in candidates {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: candidate) != nil {
                return candidate
            }
        }
        return candidates.first ?? appGroupID
    }

    public static func candidateAppGroupIDs(bundle: Bundle = .main) -> [String] {
        var result: [String] = []
        var seen = Set<String>()

        func appendUnique(_ id: String) {
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !seen.contains(trimmed) {
                seen.insert(trimmed)
                result.append(trimmed)
            }
        }

        for profileData in provisioningProfileDatas(for: bundle) {
            for id in extractAllAppGroupIDs(fromMobileProvisionData: profileData) {
                appendUnique(id)
            }
        }
        appendUnique(appGroupID)
        return result
    }

    /// Dynamically discovers a shared Keychain Access Group from `embedded.mobileprovision`
    /// so the app and widget extension can still share snapshots via Keychain even if a sideloader
    /// strips or mismatches `com.apple.security.application-groups`.
    public static func resolveKeychainAccessGroup(bundle: Bundle = .main) -> String? {
        for profileData in provisioningProfileDatas(for: bundle) {
            if let group = extractKeychainAccessGroup(fromMobileProvisionData: profileData) {
                return group
            }
        }
        return nil
    }

    private static func provisioningProfileDatas(for bundle: Bundle) -> [Data] {
        var datas: [Data] = []
        if let profileURL = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: profileURL) {
            datas.append(data)
        }
        // When running inside PlugIns/KretaStudentWidgets.appex, also inspect the parent .app bundle
        let bundleURL = bundle.bundleURL
        if bundleURL.pathExtension.lowercased() == "appex" {
            let parentAppURL = bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            let parentProfileURL = parentAppURL.appendingPathComponent("embedded.mobileprovision")
            if let data = try? Data(contentsOf: parentProfileURL) {
                datas.append(data)
            }
        }
        return datas
    }

    private static func extractEntitlements(fromMobileProvisionData data: Data) -> [String: Any]? {
        guard let startMarker = "<plist".data(using: .ascii),
              let endMarker = "</plist>".data(using: .ascii),
              let startRange = data.range(of: startMarker),
              let endRange = data.range(of: endMarker, options: [], in: startRange.lowerBound..<data.endIndex) else {
            return nil
        }

        let plistData = data[startRange.lowerBound..<endRange.upperBound]
        guard let plist = try? PropertyListSerialization.propertyList(from: Data(plistData), options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else {
            return nil
        }
        return entitlements
    }

    public static func extractAllAppGroupIDs(fromMobileProvisionData data: Data) -> [String] {
        guard let entitlements = extractEntitlements(fromMobileProvisionData: data),
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }

        let nonEmpty = groups
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        // Put kretastudent-matching groups first while preserving all candidates
        let preferred = nonEmpty.filter { $0.lowercased().contains("kretastudent") }
        let others = nonEmpty.filter { !$0.lowercased().contains("kretastudent") }
        return preferred + others
    }

    public static func extractAppGroupID(fromMobileProvisionData data: Data) -> String? {
        extractAllAppGroupIDs(fromMobileProvisionData: data).first
    }

    public static func extractKeychainAccessGroup(fromMobileProvisionData data: Data) -> String? {
        guard let entitlements = extractEntitlements(fromMobileProvisionData: data) else {
            return nil
        }
        if let groups = entitlements["keychain-access-groups"] as? [String] {
            for raw in groups {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if trimmed.hasSuffix(".*") {
                    let prefix = String(trimmed.dropLast(1)) // keeps trailing dot, e.g. "TEAMID."
                    return "\(prefix)hu.kretastudent.widget.shared"
                }
                return trimmed
            }
        }
        // Fallback: derive from application-identifier Team ID prefix if wildcard keychain access is granted
        if let appID = entitlements["application-identifier"] as? String,
           let dotIdx = appID.firstIndex(of: ".") {
            let teamPrefix = String(appID[...dotIdx]) // e.g. "ABC123XYZ9."
            return "\(teamPrefix)hu.kretastudent.widget.shared"
        }
        return nil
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
        func offset(_ minutes: Int) -> Date {
            referenceDate.addingTimeInterval(TimeInterval(minutes * 60))
        }
        func dayOffset(_ days: Int) -> Date {
            let day = cal.date(byAdding: .day, value: days, to: baseDay) ?? baseDay
            return cal.date(bySettingHour: 8, minute: 0, second: 0, of: day) ?? referenceDate
        }

        return WidgetSnapshot(
            studentFirstName: "Anna",
            instituteName: "Minta Gimnázium",
            languageCode: languageCode,
            overallAverage: 4.65,
            lessons: [
                WidgetLesson(id: 1, subject: "Matematika", classroom: "204", teacherName: "Dr. Szabó Péter", periodNumber: 2, startDate: offset(-15), endDate: offset(30), hasHomework: true),
                WidgetLesson(id: 2, subject: "Informatika", classroom: "Inf-2", teacherName: "Nagy Gábor", periodNumber: 3, startDate: offset(40), endDate: offset(85)),
                WidgetLesson(id: 3, subject: "Angol nyelv", classroom: "112", teacherName: "Tóth Eszter", periodNumber: 4, startDate: offset(100), endDate: offset(145), hasExam: true),
                WidgetLesson(id: 4, subject: "Történelem", classroom: "305", teacherName: "Horváth László", periodNumber: 5, startDate: offset(155), endDate: offset(200))
            ],
            upcomingHomework: [
                WidgetHomework(id: "hw1", subject: "Matematika", text: "142. oldal 4–8. feladatok", deadline: dayOffset(1)),
                WidgetHomework(id: "hw2", subject: "Angol nyelv", text: "Unit 5 Workbook p.34", deadline: dayOffset(2))
            ],
            upcomingExams: [
                WidgetExam(id: "ex1", subject: "Fizika", title: "Kinematika témazáró", date: dayOffset(3))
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

// MARK: - App Group + Shared Keychain Persistence Store

public final class WidgetSnapshotStore: @unchecked Sendable {
    public static let shared = WidgetSnapshotStore()

    public let activeAppGroupID: String
    public let activeKeychainAccessGroup: String?
    private let sharedDirectoryURL: URL?
    private let defaults: UserDefaults
    private let useSharedKeychain: Bool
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
        useSharedKeychain: Bool? = nil,
        reloadTimelines: (() -> Void)? = nil
    ) {
        let resolvedGroup = appGroupID ?? KretaWidgetConstants.resolveAppGroupID()
        self.activeAppGroupID = resolvedGroup
        let isTestIsolated = (defaults != nil)
        self.useSharedKeychain = useSharedKeychain ?? !isTestIsolated
        self.activeKeychainAccessGroup = self.useSharedKeychain
            ? KretaWidgetConstants.resolveKeychainAccessGroup()
            : nil

        if let sharedDirectoryURL {
            self.sharedDirectoryURL = sharedDirectoryURL
        } else if isTestIsolated {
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
        // 1. Prefer file-backed snapshot in the shared App Group container (no cfprefsd lag)
        if let fileURL = snapshotFileURL,
           let fileData = try? Data(contentsOf: fileURL),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: fileData) {
            return decoded
        }
        // 2. Shared App Group UserDefaults
        if let data = defaults.data(forKey: KretaWidgetConstants.snapshotStorageKey),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: data) {
            return decoded
        }
        // 3. Shared Keychain Access Group fallback (works across app & widget even if sideloader strips App Groups!)
        if useSharedKeychain,
           let kcData = loadFromSharedKeychain(),
           let decoded = try? decoder.decode(WidgetSnapshot.self, from: kcData) {
            return decoded
        }
        return nil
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
        if useSharedKeychain {
            saveToSharedKeychain(data)
        }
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
        if useSharedKeychain {
            deleteFromSharedKeychain()
        }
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

    // MARK: - Shared Keychain Fallback Helpers

    private func keychainBaseQuery() -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: KretaWidgetConstants.keychainService,
            kSecAttrAccount as String: KretaWidgetConstants.keychainAccount
        ]
        if let accessGroup = activeKeychainAccessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    private func saveToSharedKeychain(_ data: Data) {
        deleteFromSharedKeychain()
        var query = keychainBaseQuery()
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(query as CFDictionary, nil)
        // If explicit accessGroup failed (e.g. signer didn't include that specific group), retry default team group
        if status != errSecSuccess && activeKeychainAccessGroup != nil {
            var fallback: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: KretaWidgetConstants.keychainService,
                kSecAttrAccount as String: KretaWidgetConstants.keychainAccount,
                kSecValueData as String: data,
                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
            ]
            SecItemDelete(fallback as CFDictionary)
            SecItemAdd(fallback as CFDictionary, nil)
        }
    }

    private func loadFromSharedKeychain() -> Data? {
        var query = keychainBaseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            return data
        }
        if activeKeychainAccessGroup != nil {
            let fallback: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: KretaWidgetConstants.keychainService,
                kSecAttrAccount as String: KretaWidgetConstants.keychainAccount,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            var fbResult: AnyObject?
            if SecItemCopyMatching(fallback as CFDictionary, &fbResult) == errSecSuccess,
               let data = fbResult as? Data {
                return data
            }
        }
        return nil
    }

    private func deleteFromSharedKeychain() {
        SecItemDelete(keychainBaseQuery() as CFDictionary)
        if activeKeychainAccessGroup != nil {
            let fallback: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: KretaWidgetConstants.keychainService,
                kSecAttrAccount as String: KretaWidgetConstants.keychainAccount
            ]
            SecItemDelete(fallback as CFDictionary)
        }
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
