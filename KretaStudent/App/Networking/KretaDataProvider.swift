import Foundation

/// Abstraction separating ViewModels from live network, disk-cached live sessions, and synthetic demo data.
public protocol KretaDataProvider: Sendable {
    func loadProfile() async throws -> StudentProfile
    func loadMaintenanceWarning() async -> MaintenanceWarning
    func loadSchoolWeeks() async throws -> [SchoolWeek]
    func loadTimetable(start: Date, end: Date) async throws -> [TimetableLesson]
    func loadSubjectSummaries() async throws -> [SubjectGradeSummary]
    func loadSubjectEvaluations(subjectId: Int, subjectName: String) async throws -> [EvaluationItem]
    func loadHomework() async throws -> [HomeworkItem]
    func loadAnnouncedExams() async throws -> [AnnouncedExam]
    func loadAbsences() async throws -> [AbsenceItem]
    func loadTeacherNotes() async throws -> [TeacherNote]
    func loadNoticeboard() async throws -> [NoticeboardEntry]
    func loadInboxMessages() async throws -> [InboxMessage]

    // Instant disk-cache hydration hooks (nil when uncached or in Demo Mode)
    func cachedProfile() async -> StudentProfile?
    func cachedSchoolWeeks() async -> [SchoolWeek]?
    func cachedTimetable(start: Date, end: Date) async -> [TimetableLesson]?
    func cachedSubjectSummaries() async -> [SubjectGradeSummary]?
    func cachedSubjectEvaluations(subjectId: Int, subjectName: String) async -> [EvaluationItem]?
    func cachedHomework() async -> [HomeworkItem]?
    func cachedAnnouncedExams() async -> [AnnouncedExam]?
    func cachedAbsences() async -> [AbsenceItem]?
    func cachedTeacherNotes() async -> [TeacherNote]?
    func cachedNoticeboard() async -> [NoticeboardEntry]?
    func cachedInboxMessages() async -> [InboxMessage]?
}

public extension KretaDataProvider {
    func cachedProfile() async -> StudentProfile? { nil }
    func cachedSchoolWeeks() async -> [SchoolWeek]? { nil }
    func cachedTimetable(start: Date, end: Date) async -> [TimetableLesson]? { nil }
    func cachedSubjectSummaries() async -> [SubjectGradeSummary]? { nil }
    func cachedSubjectEvaluations(subjectId: Int, subjectName: String) async -> [EvaluationItem]? { nil }
    func cachedHomework() async -> [HomeworkItem]? { nil }
    func cachedAnnouncedExams() async -> [AnnouncedExam]? { nil }
    func cachedAbsences() async -> [AbsenceItem]? { nil }
    func cachedTeacherNotes() async -> [TeacherNote]? { nil }
    func cachedNoticeboard() async -> [NoticeboardEntry]? { nil }
    func cachedInboxMessages() async -> [InboxMessage]? { nil }
}

/// Deterministic cache keys shared across live sync, cache hydration, and post-login warm-up.
public enum KretaCacheKey {
    public static let profile = "profile"
    public static let schoolWeeks = "school_weeks"
    public static let subjectSummaries = "subject_summaries"
    public static let homework = "homework"
    public static let announcedExams = "announced_exams"
    public static let absences = "absences"
    public static let teacherNotes = "teacher_notes"
    public static let noticeboard = "noticeboard"
    public static let inboxMessages = "inbox_messages"

    public static func timetable(start: Date, end: Date) -> String {
        let monday = KretaDateParser.mondayOfWeek(containing: start)
        let canonicalEnd = Calendar(identifier: .gregorian).date(byAdding: .day, value: 5, to: monday) ?? end
        return "timetable_\(KretaDateParser.apiDateString(from: monday))_\(KretaDateParser.apiDateString(from: canonicalEnd))"
    }

    public static func subjectEvaluations(subjectId: Int) -> String {
        "subject_evaluations_\(subjectId)"
    }
}

// MARK: - Persistent Disk-Caching Decorator
/// Wraps a live `KretaDataProvider` with persistent disk caching:
/// - Writes every successful live response to `PersistentDataCache`.
/// - Provides instant cached snapshots on cold launch via `cached*()`.
/// - Falls back to disk cache gracefully when offline or when KRÉTA's session cookie has expired,
///   signaling `AppState` to offer a non-disruptive re-login that refreshes the cache.
public actor CachingKretaDataProvider: KretaDataProvider {
    private let upstream: any KretaDataProvider
    private let cache: PersistentDataCache
    private let instituteCode: String
    private let onLiveSyncSuccess: (@Sendable (Date) async -> Void)?
    private let onSessionExpired: (@Sendable (Bool) async -> Void)?
    private let onOfflineFallback: (@Sendable () async -> Void)?

    private var isSessionKnownExpired: Bool = false

    public init(
        upstream: any KretaDataProvider,
        cache: PersistentDataCache,
        instituteCode: String,
        onLiveSyncSuccess: (@Sendable (Date) async -> Void)? = nil,
        onSessionExpired: (@Sendable (Bool) async -> Void)? = nil,
        onOfflineFallback: (@Sendable () async -> Void)? = nil
    ) {
        self.upstream = upstream
        self.cache = cache
        self.instituteCode = instituteCode
        self.onLiveSyncSuccess = onLiveSyncSuccess
        self.onSessionExpired = onSessionExpired
        self.onOfflineFallback = onOfflineFallback
    }

    public func resetSessionExpirationProbe() {
        isSessionKnownExpired = false
    }

    // MARK: - Instant Cache Hydration

    public func cachedProfile() async -> StudentProfile? {
        await cache.load(StudentProfile.self, forKey: KretaCacheKey.profile, instituteCode: instituteCode)?
            .withoutLiveSessionTimer()
    }

    public func cachedSchoolWeeks() async -> [SchoolWeek]? {
        await cache.load([SchoolWeek].self, forKey: KretaCacheKey.schoolWeeks, instituteCode: instituteCode)
    }

    public func cachedTimetable(start: Date, end: Date) async -> [TimetableLesson]? {
        await cache.load([TimetableLesson].self, forKey: KretaCacheKey.timetable(start: start, end: end), instituteCode: instituteCode)
    }

    public func cachedSubjectSummaries() async -> [SubjectGradeSummary]? {
        await cache.load([SubjectGradeSummary].self, forKey: KretaCacheKey.subjectSummaries, instituteCode: instituteCode)
    }

    public func cachedSubjectEvaluations(subjectId: Int, subjectName: String) async -> [EvaluationItem]? {
        await cache.load([EvaluationItem].self, forKey: KretaCacheKey.subjectEvaluations(subjectId: subjectId), instituteCode: instituteCode)
    }

    public func cachedHomework() async -> [HomeworkItem]? {
        await cache.load([HomeworkItem].self, forKey: KretaCacheKey.homework, instituteCode: instituteCode)
    }

    public func cachedAnnouncedExams() async -> [AnnouncedExam]? {
        await cache.load([AnnouncedExam].self, forKey: KretaCacheKey.announcedExams, instituteCode: instituteCode)
    }

    public func cachedAbsences() async -> [AbsenceItem]? {
        await cache.load([AbsenceItem].self, forKey: KretaCacheKey.absences, instituteCode: instituteCode)
    }

    public func cachedTeacherNotes() async -> [TeacherNote]? {
        await cache.load([TeacherNote].self, forKey: KretaCacheKey.teacherNotes, instituteCode: instituteCode)
    }

    public func cachedNoticeboard() async -> [NoticeboardEntry]? {
        await cache.load([NoticeboardEntry].self, forKey: KretaCacheKey.noticeboard, instituteCode: instituteCode)
    }

    public func cachedInboxMessages() async -> [InboxMessage]? {
        await cache.load([InboxMessage].self, forKey: KretaCacheKey.inboxMessages, instituteCode: instituteCode)
    }

    // MARK: - Revalidating Loads with Persistent Cache Fallback

    public func loadProfile() async throws -> StudentProfile {
        try await fetchAndCache(
            key: KretaCacheKey.profile,
            transformFallback: { $0.withoutLiveSessionTimer() },
            fetch: { [upstream] in try await upstream.loadProfile() }
        )
    }

    public func loadMaintenanceWarning() async -> MaintenanceWarning {
        guard !isSessionKnownExpired else { return MaintenanceWarning() }
        return await upstream.loadMaintenanceWarning()
    }

    public func loadSchoolWeeks() async throws -> [SchoolWeek] {
        try await fetchAndCache(
            key: KretaCacheKey.schoolWeeks,
            fetch: { [upstream] in try await upstream.loadSchoolWeeks() }
        )
    }

    public func loadTimetable(start: Date, end: Date) async throws -> [TimetableLesson] {
        try await fetchAndCache(
            key: KretaCacheKey.timetable(start: start, end: end),
            fetch: { [upstream] in try await upstream.loadTimetable(start: start, end: end) }
        )
    }

    public func loadSubjectSummaries() async throws -> [SubjectGradeSummary] {
        try await fetchAndCache(
            key: KretaCacheKey.subjectSummaries,
            fetch: { [upstream] in try await upstream.loadSubjectSummaries() }
        )
    }

    public func loadSubjectEvaluations(subjectId: Int, subjectName: String) async throws -> [EvaluationItem] {
        try await fetchAndCache(
            key: KretaCacheKey.subjectEvaluations(subjectId: subjectId),
            fetch: { [upstream] in try await upstream.loadSubjectEvaluations(subjectId: subjectId, subjectName: subjectName) }
        )
    }

    public func loadHomework() async throws -> [HomeworkItem] {
        try await fetchAndCache(
            key: KretaCacheKey.homework,
            fetch: { [upstream] in try await upstream.loadHomework() }
        )
    }

    public func loadAnnouncedExams() async throws -> [AnnouncedExam] {
        try await fetchAndCache(
            key: KretaCacheKey.announcedExams,
            fetch: { [upstream] in try await upstream.loadAnnouncedExams() }
        )
    }

    public func loadAbsences() async throws -> [AbsenceItem] {
        try await fetchAndCache(
            key: KretaCacheKey.absences,
            fetch: { [upstream] in try await upstream.loadAbsences() }
        )
    }

    public func loadTeacherNotes() async throws -> [TeacherNote] {
        try await fetchAndCache(
            key: KretaCacheKey.teacherNotes,
            fetch: { [upstream] in try await upstream.loadTeacherNotes() }
        )
    }

    public func loadNoticeboard() async throws -> [NoticeboardEntry] {
        try await fetchAndCache(
            key: KretaCacheKey.noticeboard,
            fetch: { [upstream] in try await upstream.loadNoticeboard() }
        )
    }

    public func loadInboxMessages() async throws -> [InboxMessage] {
        try await fetchAndCache(
            key: KretaCacheKey.inboxMessages,
            fetch: { [upstream] in try await upstream.loadInboxMessages() }
        )
    }

    // MARK: - Core Cache Engine

    private func fetchAndCache<Value: Codable & Sendable>(
        key: String,
        transformFallback: (@Sendable (Value) -> Value)? = nil,
        fetch: @Sendable () async throws -> Value
    ) async throws -> Value {
        if isSessionKnownExpired {
            if let cached = await cache.load(Value.self, forKey: key, instituteCode: instituteCode) {
                await onSessionExpired?(true)
                return transformFallback?(cached) ?? cached
            }
            await onSessionExpired?(false)
            throw KretaError.sessionExpired
        }

        do {
            let fresh = try await fetch()
            let now = Date()
            await cache.save(fresh, forKey: key, instituteCode: instituteCode, now: now)
            await onLiveSyncSuccess?(now)
            return fresh
        } catch let kErr as KretaError {
            if kErr == .cancelled {
                throw kErr
            }
            if kErr == .sessionExpired {
                isSessionKnownExpired = true
                if let cached = await cache.load(Value.self, forKey: key, instituteCode: instituteCode) {
                    await onSessionExpired?(true)
                    return transformFallback?(cached) ?? cached
                }
                await onSessionExpired?(false)
                throw kErr
            }
            if let cached = await cache.load(Value.self, forKey: key, instituteCode: instituteCode) {
                await onOfflineFallback?()
                return transformFallback?(cached) ?? cached
            }
            throw kErr
        } catch is CancellationError {
            throw KretaError.cancelled
        } catch {
            if let cached = await cache.load(Value.self, forKey: key, instituteCode: instituteCode) {
                await onOfflineFallback?()
                return transformFallback?(cached) ?? cached
            }
            throw KretaError.networkFailure(error.localizedDescription)
        }
    }
}

// MARK: - Live Verified API Implementation
public actor LiveKretaDataProvider: KretaDataProvider {
    private let client: KretaAPIClient
    private let studentSession: StudentSession
    private var cachedGradesBootstrap: GradesBootstrapParams?

    public init(client: KretaAPIClient, studentSession: StudentSession) {
        self.client = client
        self.studentSession = studentSession
    }

    public func loadProfile() async throws -> StudentProfile {
        async let layout = client.fetchJSON(.layoutInformation(), as: LayoutInformation.self, studentSession: studentSession, cacheTTL: 60)
        async let locations = try? client.fetchKendoGrid(.institutionLocations(), itemType: InstitutionLocation.self, studentSession: studentSession, cacheTTL: 300)
        async let remainingRaw = try? client.fetchData(.remainingSessionTime(), studentSession: studentSession)
        async let unread = try? client.fetchJSON(.unreadMessagesRecheck(), as: UnreadMessagesCount.self, studentSession: studentSession)

        let layoutInfo = try await layout
        let resolvedLocations = await locations
        let resolvedRemaining = await remainingRaw
        let resolvedUnread = await unread

        let hq = resolvedLocations?.first(where: { $0.isHeadquarters }) ?? resolvedLocations?.first
        let remainingSec = resolvedRemaining
            .flatMap { String(data: $0, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .flatMap(Int.init)
        let unreadCount = resolvedUnread?.count ?? Int(layoutInfo.userMenu?.messageCount ?? "0") ?? 0

        return StudentProfile(
            displayName: layoutInfo.userMenu?.userName ?? "—",
            institutionName: layoutInfo.organizationName.isEmpty ? studentSession.instituteName : layoutInfo.organizationName,
            instituteCode: studentSession.instituteCode,
            city: hq?.city,
            email: hq?.email,
            phone: hq?.phone,
            unreadMessageCount: unreadCount,
            sessionRemainingSeconds: remainingSec,
            isDemoMode: false
        )
    }

    public func loadMaintenanceWarning() async -> MaintenanceWarning {
        (try? await client.fetchJSON(.maintenanceWarning(), as: MaintenanceWarning.self, studentSession: studentSession))
            ?? MaintenanceWarning()
    }

    public func loadSchoolWeeks() async throws -> [SchoolWeek] {
        try await client.fetchJSON(.schoolWeeks(), as: [SchoolWeek].self, studentSession: studentSession, cacheTTL: 600)
    }

    public func loadTimetable(start: Date, end: Date) async throws -> [TimetableLesson] {
        let items = try await client.fetchJSON(.timetable(start: start, end: end), as: [TimetableLesson].self, studentSession: studentSession, cacheTTL: 120)
        return items.filter { !$0.isDeleted }.sorted { ($0.startDate ?? .distantPast) < ($1.startDate ?? .distantPast) }
    }

    private func ensureGradesBootstrap() async throws -> GradesBootstrapParams {
        if let existing = cachedGradesBootstrap {
            return existing
        }

        let htmlData = try await client.fetchData(.gradesBootstrapPage(), studentSession: studentSession, cacheTTL: 300)
        let html = String(data: htmlData, encoding: .utf8) ?? ""
        guard let parsed = HTMLUtilities.parseGradesBootstrapHTML(html) else {
            throw KretaError.decodingFailure("Missing grades bootstrap parameters")
        }
        cachedGradesBootstrap = parsed
        return parsed
    }

    public func loadSubjectSummaries() async throws -> [SubjectGradeSummary] {
        let params = try await ensureGradesBootstrap()
        return try await client.fetchKendoGrid(.gradesSummary(params: params), itemType: SubjectGradeSummary.self, studentSession: studentSession, cacheTTL: 120)
    }

    public func loadSubjectEvaluations(subjectId: Int, subjectName: String) async throws -> [EvaluationItem] {
        let params = try await ensureGradesBootstrap()
        let items = try await client.fetchKendoGrid(.gradesDetail(subjectId: subjectId, params: params), itemType: EvaluationItem.self, studentSession: studentSession, cacheTTL: 120)
        return items
            .filter { !$0.isDeleted }
            .map { var copy = $0; copy.subjectName = subjectName; return copy }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    public func loadHomework() async throws -> [HomeworkItem] {
        try await client.fetchKendoGrid(.homework(hidePast: true), itemType: HomeworkItem.self, studentSession: studentSession, cacheTTL: 120)
    }

    public func loadAnnouncedExams() async throws -> [AnnouncedExam] {
        try await client.fetchKendoGrid(.announcedExams(hidePast: true), itemType: AnnouncedExam.self, studentSession: studentSession, cacheTTL: 120)
    }

    public func loadAbsences() async throws -> [AbsenceItem] {
        try await client.fetchKendoGrid(.absences(), itemType: AbsenceItem.self, studentSession: studentSession, cacheTTL: 120)
    }

    public func loadTeacherNotes() async throws -> [TeacherNote] {
        try await client.fetchKendoGrid(.teacherNotes(), itemType: TeacherNote.self, studentSession: studentSession, cacheTTL: 180)
    }

    public func loadNoticeboard() async throws -> [NoticeboardEntry] {
        let resp = try await client.fetchJSON(.noticeboard(), as: NoticeboardResponse.self, studentSession: studentSession, cacheTTL: 180)
        return resp.items
    }

    public func loadInboxMessages() async throws -> [InboxMessage] {
        guard studentSession.bffCookieHeader != nil else { return [] }
        let page = try await client.fetchJSON(.inboxMessages(), as: InboxPageResponse.self, studentSession: studentSession, cacheTTL: 120)
        return page.items
    }
}

// MARK: - Synthetic Sanitized Demo Provider (Zero Real PII)
public final class DemoKretaDataProvider: KretaDataProvider, Sendable {
    public init() {}

    private func iso(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = KretaDateParser.budapestTimeZone
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: date)
    }

    private func day(_ offset: Int, hour: Int, minute: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = KretaDateParser.budapestTimeZone
        let base = cal.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        return cal.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
    }

    public func loadProfile() async throws -> StudentProfile {
        StudentProfile(
            displayName: "Kovács Anna",
            institutionName: "Minta Általános Iskola és Gimnázium",
            instituteCode: "minta-gimnazium",
            city: "Budapest",
            email: "titkarsag@minta-iskola.example",
            phone: "+36 1 555 0100",
            unreadMessageCount: 2,
            sessionRemainingSeconds: 2520,
            isDemoMode: true
        )
    }

    public func loadMaintenanceWarning() async -> MaintenanceWarning {
        MaintenanceWarning(isMaintenance: false, durationMinutes: 0)
    }

    public func loadSchoolWeeks() async throws -> [SchoolWeek] {
        let monday = KretaDateParser.mondayOfWeek(containing: Date())
        let cal = Calendar(identifier: .gregorian)
        return (-1...2).compactMap { offset in
            guard let start = cal.date(byAdding: .weekOfYear, value: offset, to: monday),
                  let end = cal.date(byAdding: .day, value: 6, to: start) else { return nil }
            let val = KretaDateParser.apiDateString(from: start)
            let label = "\(14 + offset). hét (\(KretaDateParser.apiDateString(from: start)) – \(KretaDateParser.apiDateString(from: end)))"
            return SchoolWeek(value: val, text: label, isSelected: offset == 0)
        }
    }

    public func loadTimetable(start: Date, end: Date) async throws -> [TimetableLesson] {
        let monday = KretaDateParser.mondayOfWeek(containing: start)
        let days = KretaDateParser.weekDays(startingFrom: monday, count: 5)
        let schedule: [[(String, String, String, String, Bool, Bool, Bool, Bool)]] = [
            [
                ("Matematika", "Dr. Szabó Péter", "204-es terem", "Másodfokú egyenletek megoldóképlete", false, false, true, true),
                ("Magyar irodalom", "Kiss Mária", "108-as terem", "Arany János balladái", false, false, false, false),
                ("Történelem", "Nagy Eszter", "112-es terem", "Az ipari forradalom hatásai", false, true, false, false),
                ("Angol nyelv", "Horváth Dóra", "Nyelvi labor 2", "Academic essay structure", false, false, true, false),
                ("Fizika", "Molnár László", "Fizika előadó", "Newton törvényei gyakorlás", false, false, false, false),
                ("Testnevelés", "Tóth Gábor", "Tornaterem", "", true, false, false, false)
            ],
            [
                ("Informatika", "Varga Bence", "Infó 1", "Algoritmusok és adatszerkezetek", false, false, true, false),
                ("Matematika", "Dr. Szabó Péter", "204-es terem", "Gyökös egyenletek", false, false, false, false),
                ("Biológia", "Farkas Klára", "Bio labor", "Sejtosztódás szakaszai", false, false, false, true),
                ("Angol nyelv", "Horváth Dóra", "Nyelvi labor 2", "Listening comprehension", false, false, false, false),
                ("Magyar nyelvtan", "Kiss Mária", "108-as terem", "Összetett mondatok elemzése", false, false, false, false)
            ],
            [
                ("Történelem", "Nagy Eszter", "112-es terem", "Reformkor Magyarországon", false, false, false, false),
                ("Kémia", "Farkas Klára", "Kémia labor", "Sav-bázis reakciók", false, false, true, false),
                ("Matematika", "Dr. Szabó Péter", "204-es terem", "Témazáró előkészítő", false, false, false, true),
                ("Fizika", "Molnár László", "Fizika előadó", "Munka és energia", false, false, false, false),
                ("Magyar irodalom", "Kiss Mária", "108-as terem", "Petőfi Sándor költészete", false, false, false, false)
            ],
            [
                ("Angol nyelv", "Horváth Dóra", "Nyelvi labor 2", "Debate club & speaking", false, false, false, false),
                ("Matematika", "Dr. Szabó Péter", "204-es terem", "Témazáró dolgozat", false, false, false, true),
                ("Informatika", "Varga Bence", "Infó 1", "SwiftUI alapok és hálózatkezelés", false, false, true, false),
                ("Földrajz", "Németh Tamás", "201-es terem", "Európa gazdaságföldrajza", false, false, false, false),
                ("Osztályfőnöki", "Nagy Eszter", "112-es terem", "Félévi egyeztetés", false, false, false, false)
            ],
            [
                ("Magyar irodalom", "Kiss Mária", "108-as terem", "Szövegértési gyakorlat", false, false, false, false),
                ("Biológia", "Farkas Klára", "Bio labor", "Genetika alapfogalmai", false, false, false, false),
                ("Történelem", "Nagy Eszter", "112-es terem", "1848–49 forradalom", false, false, false, false),
                ("Testnevelés", "Tóth Gábor", "Tornaterem", "Kosárlabda", false, false, false, false)
            ]
        ]

        let periods: [(Int, Int, Int, Int)] = [
            (8, 0, 8, 45),
            (8, 55, 9, 40),
            (9, 50, 10, 35),
            (10, 45, 11, 30),
            (11, 45, 12, 30),
            (12, 40, 13, 25)
        ]

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = KretaDateParser.budapestTimeZone
        var results: [TimetableLesson] = []
        var nextId = 500_000

        for (dayIdx, date) in days.enumerated() {
            let dayLessons = schedule[dayIdx % schedule.count]
            let midnight = cal.startOfDay(for: date)
            for (pIdx, entry) in dayLessons.enumerated() {
                let p = periods[pIdx % periods.count]
                let sDate = cal.date(bySettingHour: p.0, minute: p.1, second: 0, of: date) ?? date
                let eDate = cal.date(bySettingHour: p.2, minute: p.3, second: 0, of: date) ?? date
                let isPast = eDate < Date()
                let oraType = entry.4 ? 6 : (isPast ? 2 : 1)
                results.append(
                    TimetableLesson(
                        id: nextId,
                        datumRaw: iso(midnight),
                        startRaw: iso(sDate),
                        endRaw: iso(eDate),
                        periodNumber: pIdx + 1,
                        periodLabel: "\(pIdx + 1). óra",
                        oraType: oraType,
                        subject: entry.0,
                        subjectCategory: entry.0,
                        topic: entry.3,
                        title: "\(entry.0)-10.A\n\(entry.1)\n(\(entry.2))",
                        recurrence: "Minden héten",
                        isCancelled: entry.4,
                        substitutionId: entry.5 ? 881 : nil,
                        hasHomework: entry.6,
                        hasAnnouncedExam: entry.7
                    )
                )
                nextId += 1
            }
        }
        return results
    }

    public func loadSubjectSummaries() async throws -> [SubjectGradeSummary] {
        [
            SubjectGradeSummary(id: 1, subjectId: 2001, subjectName: "Matematika", average: 4.60, classAverage: 3.82),
            SubjectGradeSummary(id: 2, subjectId: 2002, subjectName: "Informatika", average: 5.00, classAverage: 4.35),
            SubjectGradeSummary(id: 3, subjectId: 2003, subjectName: "Történelem", average: 4.33, percentageAverage: 0.87, classAverage: 3.94),
            SubjectGradeSummary(id: 4, subjectId: 2004, subjectName: "Angol nyelv", average: 4.75, classAverage: 4.18),
            SubjectGradeSummary(id: 5, subjectId: 2005, subjectName: "Magyar irodalom", average: 4.25, classAverage: 3.90),
            SubjectGradeSummary(id: 6, subjectId: 2006, subjectName: "Fizika", average: 4.00, classAverage: 3.56)
        ]
    }

    public func loadSubjectEvaluations(subjectId: Int, subjectName: String) async throws -> [EvaluationItem] {
        let base: [(Int, Int, String, String, String, Int, String)] = {
            switch subjectId {
            case 2001:
                return [
                    (801, -2, "Jeles(5)", "Órai munka", "Másodfokú egyenletek gyakorlás", 100, "Dr. Szabó Péter"),
                    (802, -12, "Jeles(5)", "Témazáró dolgozat", "Függvények és transzformációk", 200, "Dr. Szabó Péter"),
                    (803, -24, "Jó(4)", "Röpdolgozat", "Lineáris egyenletrendszerek", 100, "Dr. Szabó Péter"),
                    (804, -38, "Jó(4)", "Felelés", "Számelmélet összefoglalás", 100, "Dr. Szabó Péter")
                ]
            case 2002:
                return [
                    (811, -3, "Jeles(5)", "Projektmunka", "iOS kliens architektúra bemutató", 200, "Varga Bence"),
                    (812, -19, "Jeles(5)", "Gyakorlati feladat", "Adatszerkezetek Pythonban", 100, "Varga Bence")
                ]
            case 2003:
                return [
                    (821, -5, "Jeles(5)", "Esszé", "Reformkori programok elemzése", 100, "Nagy Eszter"),
                    (822, -16, "Jó(4)", "Témazáró dolgozat", "Ipari forradalom", 200, "Nagy Eszter")
                ]
            case 2004:
                return [
                    (831, -4, "Jeles(5)", "Beszámoló", "Academic presentation", 200, "Horváth Dóra"),
                    (832, -21, "Jó(4)", "Szódolgozat", "Unit 4 vocabulary", 100, "Horváth Dóra")
                ]
            case 2005:
                return [
                    (841, -7, "Jeles(5)", "Elemzés", "Arany János balladái", 100, "Kiss Mária"),
                    (842, -26, "Jó(4)", "Témazáró dolgozat", "Romantika irodalma", 200, "Kiss Mária")
                ]
            default:
                return [
                    (851, -9, "Jó(4)", "Témazáró dolgozat", "Kinematika és dinamika", 200, "Molnár László"),
                    (852, -28, "Jó(4)", "Órai feladat", "Grafikonok elemzése", 100, "Molnár László")
                ]
            }
        }()

        return base.map { item in
            EvaluationItem(
                id: item.0,
                dateRaw: iso(day(item.1, hour: 10, minute: 0)),
                recordedRaw: iso(day(item.1, hour: 14, minute: 15)),
                typeName: "Évközi jegy/értékelés",
                modeName: item.3,
                gradeLabel: item.2,
                displayText: item.2,
                topic: item.4,
                weightPercent: item.5,
                teacherName: item.6,
                subjectName: subjectName
            )
        }
    }

    public func loadHomework() async throws -> [HomeworkItem] {
        [
            HomeworkItem(
                subjectId: 2001,
                eventId: 500_000,
                subjectName: "Matematika",
                teacherName: "Dr. Szabó Péter",
                text: "Tankönyv 114. oldal 3–6. feladatok megoldása füzetbe, diszkrimináns vizsgálattal.",
                assignedDateRaw: iso(day(-1, hour: 9, minute: 0)),
                deadlineRaw: iso(day(1, hour: 8, minute: 0))
            ),
            HomeworkItem(
                subjectId: 2004,
                eventId: 500_003,
                subjectName: "Angol nyelv",
                teacherName: "Horváth Dóra",
                text: "Write a 200-word opinion essay on digital learning tools in schools.",
                assignedDateRaw: iso(day(-2, hour: 11, minute: 0)),
                deadlineRaw: iso(day(2, hour: 10, minute: 45))
            ),
            HomeworkItem(
                subjectId: 2002,
                eventId: 500_006,
                subjectName: "Informatika",
                teacherName: "Varga Bence",
                text: "Készíts egy rövid folyamatábrát a bináris keresés lépéseiről.",
                assignedDateRaw: iso(day(-1, hour: 12, minute: 0)),
                deadlineRaw: iso(day(4, hour: 8, minute: 0))
            )
        ]
    }

    public func loadAnnouncedExams() async throws -> [AnnouncedExam] {
        [
            AnnouncedExam(
                id: "50001",
                examDateRaw: iso(day(2, hour: 8, minute: 55)),
                weekdayName: "Csütörtök",
                periodNumber: 2,
                teacherName: "Dr. Szabó Péter",
                subjectName: "Matematika",
                classGroupName: "10.A",
                modeName: "Témazáró dolgozat",
                title: "Másodfokú egyenletek és egyenlőtlenségek",
                announcedDateRaw: iso(day(-5, hour: 10, minute: 0))
            ),
            AnnouncedExam(
                id: "50002",
                examDateRaw: iso(day(5, hour: 9, minute: 50)),
                weekdayName: "Péntek",
                periodNumber: 3,
                teacherName: "Farkas Klára",
                subjectName: "Biológia",
                classGroupName: "10.A",
                modeName: "Írásbeli felelet",
                title: "Sejtosztódás és genetika alapjai",
                announcedDateRaw: iso(day(-3, hour: 11, minute: 0))
            )
        ]
    }

    public func loadAbsences() async throws -> [AbsenceItem] {
        [
            AbsenceItem(
                id: 70001,
                absenceDateRaw: iso(day(-8, hour: 0, minute: 0)),
                periodNumber: 1,
                subjectName: "Matematika",
                topic: "Lineáris függvények",
                teacherName: "Dr. Szabó Péter",
                typeName: "Hiányzás",
                delayMinutes: nil,
                isExcused: true,
                excuseTypeName: "Orvosi igazolás"
            ),
            AbsenceItem(
                id: 70002,
                absenceDateRaw: iso(day(-8, hour: 0, minute: 0)),
                periodNumber: 2,
                subjectName: "Magyar irodalom",
                topic: "Arany János balladái",
                teacherName: "Kiss Mária",
                typeName: "Hiányzás",
                delayMinutes: nil,
                isExcused: true,
                excuseTypeName: "Orvosi igazolás"
            ),
            AbsenceItem(
                id: 70003,
                absenceDateRaw: iso(day(-3, hour: 0, minute: 0)),
                periodNumber: 1,
                subjectName: "Történelem",
                topic: "Forrásfeldolgozás",
                teacherName: "Nagy Eszter",
                typeName: "Késés",
                delayMinutes: 6,
                isExcused: false,
                excuseTypeName: nil,
                comment: "Közlekedési késés"
            )
        ]
    }

    public func loadTeacherNotes() async throws -> [TeacherNote] {
        [
            TeacherNote(
                id: 60001,
                dateRaw: iso(day(-6, hour: 15, minute: 30)),
                typeName: "Szaktanári dicséret",
                teacherName: "Dr. Szabó Péter",
                title: "Megyei matematika verseny",
                content: "Kiemelkedő felkészülés és 2. helyezés a megyei matematika versenyen."
            ),
            TeacherNote(
                id: 60002,
                dateRaw: iso(day(-14, hour: 12, minute: 10)),
                typeName: "Osztályfőnöki tájékoztató",
                teacherName: "Nagy Eszter",
                title: "Téli projekthét jelentkezés",
                content: "A téli projekthét műhelyeire péntek délutánig lehet jelentkezni az osztályfőnöknél."
            )
        ]
    }

    public func loadNoticeboard() async throws -> [NoticeboardEntry] {
        [
            NoticeboardEntry(year: "2026", month: "12", day: "12", title: "Iskolai adventi jótékonysági vásár a díszteremben", authorName: "Diákönkormányzat"),
            NoticeboardEntry(year: "2026", month: "12", day: "18", title: "Téli szünet előtti utolsó tanítási nap – rövidített órák", authorName: "Igazgatóság")
        ]
    }

    public func loadInboxMessages() async throws -> [InboxMessage] {
        [
            InboxMessage(
                id: 90001,
                messageId: 45001,
                sentDateRaw: iso(day(-1, hour: 15, minute: 10)),
                senderName: "Nagy Eszter",
                senderTitle: "Osztályfőnök",
                subject: "Félévi szülői értekezlet és tanulmányi összefoglaló",
                hasAttachment: true,
                isRead: false
            ),
            InboxMessage(
                id: 90002,
                messageId: 45002,
                sentDateRaw: iso(day(-4, hour: 9, minute: 45)),
                senderName: "Titkárság",
                senderTitle: "Adminisztráció",
                subject: "Diákigazolvány érvényesítő matrica átvétele",
                hasAttachment: false,
                isRead: true
            )
        ]
    }
}
