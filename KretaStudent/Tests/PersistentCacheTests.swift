import XCTest
@testable import KretaStudent

private final class StubPortalURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url ?? URL(string: "https://minta-gimn.e-kreta.hu")!
        let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        let body = #"{"Url":"/Intezmeny/Faliujsag","Success":true}"#.data(using: .utf8)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class InMemorySecureStore: SecureStore, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Data] = [:]

    func save(_ data: Data, forKey key: String) throws {
        lock.lock()
        defer { lock.unlock() }
        storage[key] = data
    }

    func load(forKey key: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key]
    }

    func delete(forKey key: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: key)
    }
}

private actor ControllableRemoteProvider: KretaDataProvider {
    enum Mode: Sendable {
        case online
        case sessionExpired
        case networkOffline
    }

    var mode: Mode = .online
    var studentName: String = "Kovács Anna"
    var mathAverage: Double = 4.50
    var homeworkText: String = "1. házi feladat"

    func setMode(_ newMode: Mode) {
        self.mode = newMode
    }

    func updateRemotePayload(studentName: String, mathAverage: Double, homeworkText: String) {
        self.studentName = studentName
        self.mathAverage = mathAverage
        self.homeworkText = homeworkText
    }

    private func checkMode() throws {
        switch mode {
        case .online:
            return
        case .sessionExpired:
            throw KretaError.sessionExpired
        case .networkOffline:
            throw KretaError.networkFailure("Simulated offline")
        }
    }

    func loadProfile() async throws -> StudentProfile {
        try checkMode()
        return StudentProfile(
            displayName: studentName,
            institutionName: "Minta Gimnázium",
            instituteCode: "minta-gimn",
            city: "Budapest",
            unreadMessageCount: 1,
            sessionRemainingSeconds: 2400,
            isDemoMode: false
        )
    }

    func loadMaintenanceWarning() async -> MaintenanceWarning {
        MaintenanceWarning()
    }

    func loadSchoolWeeks() async throws -> [SchoolWeek] {
        try checkMode()
        return [SchoolWeek(value: "2026-12-07", text: "15. hét", isSelected: true)]
    }

    func loadTimetable(start: Date, end: Date) async throws -> [TimetableLesson] {
        try checkMode()
        let monday = KretaDateParser.mondayOfWeek(containing: start)
        let days = KretaDateParser.weekDays(startingFrom: monday, count: 5)
        return days.enumerated().map { index, day in
            let dateStr = KretaDateParser.apiDateString(from: day)
            return TimetableLesson(
                id: 101 + index,
                datumRaw: "\(dateStr)T00:00:00",
                startRaw: "\(dateStr)T08:00:00",
                endRaw: "\(dateStr)T08:45:00",
                periodNumber: 1,
                oraType: 1,
                subject: "Matematika",
                topic: "Egyenletek",
                title: "Matematika-10.A\nDr. Szabó Péter\n(204)"
            )
        }
    }

    func loadSubjectSummaries() async throws -> [SubjectGradeSummary] {
        try checkMode()
        return [
            SubjectGradeSummary(id: 1, subjectId: 2001, subjectName: "Matematika", average: mathAverage, classAverage: 3.90)
        ]
    }

    func loadSubjectEvaluations(subjectId: Int, subjectName: String) async throws -> [EvaluationItem] {
        try checkMode()
        return [
            EvaluationItem(
                id: 901,
                dateRaw: "2026-12-01T10:00:00",
                modeName: "Témazáró",
                gradeLabel: mathAverage >= 4.8 ? "Jeles(5)" : "Jó(4)",
                displayText: mathAverage >= 4.8 ? "Jeles(5)" : "Jó(4)",
                topic: "Függvények",
                weightPercent: 200,
                teacherName: "Dr. Szabó Péter",
                subjectName: subjectName
            )
        ]
    }

    func loadHomework() async throws -> [HomeworkItem] {
        try checkMode()
        return [
            HomeworkItem(
                subjectId: 2001,
                eventId: 101,
                subjectName: "Matematika",
                teacherName: "Dr. Szabó Péter",
                text: homeworkText,
                deadlineRaw: "2026-12-12T08:00:00"
            )
        ]
    }

    func loadAnnouncedExams() async throws -> [AnnouncedExam] {
        try checkMode()
        return [
            AnnouncedExam(
                id: "501",
                examDateRaw: "2026-12-14T08:00:00",
                teacherName: "Dr. Szabó Péter",
                subjectName: "Matematika",
                modeName: "Dolgozat",
                title: " Algebra"
            )
        ]
    }

    func loadAbsences() async throws -> [AbsenceItem] {
        try checkMode()
        return [
            AbsenceItem(id: 701, absenceDateRaw: "2026-11-20T00:00:00", subjectName: "Fizika", isExcused: true)
        ]
    }

    func loadTeacherNotes() async throws -> [TeacherNote] {
        try checkMode()
        return [
            TeacherNote(id: 601, dateRaw: "2026-11-25T12:00:00", typeName: "Dicséret", title: "Verseny", content: "Szép munka!")
        ]
    }

    func loadNoticeboard() async throws -> [NoticeboardEntry] {
        try checkMode()
        return [NoticeboardEntry(year: "2026", month: "12", day: "15", title: "Téli szünet")]
    }

    func loadInboxMessages() async throws -> [InboxMessage] {
        try checkMode()
        return [
            InboxMessage(id: 801, messageId: 401, sentDateRaw: "2026-12-05T14:00:00", senderName: "Titkárság", subject: "Tájékoztató")
        ]
    }
}

@MainActor
final class PersistentCacheTests: XCTestCase {
    private var tempDir: URL!
    private var defaultsSuiteName: String!
    private var defaults: UserDefaults!

    private func makeIsolatedAPIClient() -> KretaAPIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubPortalURLProtocol.self]
        return KretaAPIClient(session: URLSession(configuration: config))
    }

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KretaCacheTests-\(UUID().uuidString)", isDirectory: true)
        defaultsSuiteName = "hu.kretastudent.tests.cache.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: defaultsSuiteName)!
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        super.tearDown()
    }

    func testDiskCachePersistsSnapshotsAcrossInstances() async {
        let firstCache = PersistentDataCache(rootDirectory: tempDir)
        let profile = StudentProfile(
            displayName: "Teszt Diák",
            institutionName: "Minta Iskola",
            instituteCode: "minta-1",
            sessionRemainingSeconds: 2700,
            isDemoMode: false
        )
        let syncTime = Date(timeIntervalSince1970: 1_765_000_000)
        await firstCache.save(profile, forKey: KretaCacheKey.profile, instituteCode: "minta-1", now: syncTime)

        // New actor instance pointing at the same disk directory simulates reopening the app
        let reopenedCache = PersistentDataCache(rootDirectory: tempDir)
        let loaded = await reopenedCache.load(StudentProfile.self, forKey: KretaCacheKey.profile, instituteCode: "minta-1")
        let lastSync = await reopenedCache.lastSyncedAt(for: "minta-1")
        let hasData = await reopenedCache.hasAnyCachedData(for: "minta-1")

        XCTAssertEqual(loaded?.displayName, "Teszt Diák")
        XCTAssertTrue(hasData)
        XCTAssertNotNil(lastSync)
    }

    func testLoginOnceCachesDataSurvivesExpiredReopenAndRefreshesOnRelogin() async {
        let remote = ControllableRemoteProvider()
        let secureStore = InMemorySecureStore()
        let diskCache = PersistentDataCache(rootDirectory: tempDir)

        let apiClient = makeIsolatedAPIClient()

        let school = InstituteItem(code: "minta-gimn", displayName: "Minta Gimnázium")
        let cookieV1 = [StoredCookie(name: "kreta.application", value: "cookie-v1", domain: "minta-gimn.e-kreta.hu")]
        let fixedWednesday = KretaDateParser.parse("2026-12-09T09:00:00")!

        // 1. First Login: populates persistent disk cache for all student tabs
        let initialAppState = AppState(
            apiClient: apiClient,
            persistentCache: diskCache,
            secureStore: secureStore,
            defaults: defaults,
            liveProviderFactory: { _, _ in remote }
        )
        await initialAppState.activateLiveSession(institute: school, portalCookies: cookieV1, now: fixedWednesday)

        XCTAssertTrue(initialAppState.isAuthenticated)
        XCTAssertFalse(initialAppState.reauthRequired)
        XCTAssertNotNil(initialAppState.lastCacheSyncDate)
        let hasCachedFiles = await diskCache.hasAnyCachedData(for: "minta-gimn")
        XCTAssertTrue(hasCachedFiles)

        // 2. Simulate closing the app and reopening hours later after KRÉTA cookie expired
        await remote.setMode(.sessionExpired)

        let reopenedDiskCache = PersistentDataCache(rootDirectory: tempDir)
        let reopenedAppState = AppState(
            apiClient: apiClient,
            persistentCache: reopenedDiskCache,
            secureStore: secureStore,
            defaults: defaults,
            liveProviderFactory: { _, _ in remote }
        )

        XCTAssertTrue(reopenedAppState.isAuthenticated)

        let dashboardVM = DashboardViewModel()
        await dashboardVM.load(using: reopenedAppState.dataProvider, now: fixedWednesday)
        XCTAssertNil(dashboardVM.error)
        XCTAssertEqual(dashboardVM.profile?.displayName, "Kovács Anna")
        XCTAssertNil(dashboardVM.profile?.sessionRemainingSeconds, "Cached fallback must strip stale live session timer")
        XCTAssertEqual(dashboardVM.overallAverage ?? 0, 4.50, accuracy: 0.001)
        XCTAssertFalse(dashboardVM.todayLessons.isEmpty)
        XCTAssertEqual(dashboardVM.upcomingHomework.first?.text, "1. házi feladat")

        // Session expired while serving cached data: user stays in app with reauthRequired banner
        XCTAssertTrue(reopenedAppState.reauthRequired)
        XCTAssertTrue(reopenedAppState.isAuthenticated)

        let gradesVM = GradesViewModel()
        await gradesVM.load(using: reopenedAppState.dataProvider)
        XCTAssertNil(gradesVM.error)
        XCTAssertEqual(gradesVM.subjects.first?.average, 4.50)
        XCTAssertFalse(gradesVM.allEvaluations.isEmpty)

        // 3. User signs in again -> refreshes the entire disk cache with updated live data
        await remote.updateRemotePayload(
            studentName: "Kovács Anna",
            mathAverage: 4.90,
            homeworkText: "Frissített 2. házi feladat"
        )
        await remote.setMode(.online)

        let genBeforeRelogin = reopenedAppState.refreshGeneration
        let cookieV2 = [StoredCookie(name: "kreta.application", value: "cookie-v2", domain: "minta-gimn.e-kreta.hu")]
        await reopenedAppState.activateLiveSession(institute: school, portalCookies: cookieV2, now: fixedWednesday)

        XCTAssertFalse(reopenedAppState.reauthRequired)
        XCTAssertGreaterThan(reopenedAppState.refreshGeneration, genBeforeRelogin)

        await gradesVM.load(using: reopenedAppState.dataProvider)
        XCTAssertEqual(gradesVM.subjects.first?.average ?? 0, 4.90, accuracy: 0.001)

        let homeworkVM = HomeworkViewModel()
        await homeworkVM.load(using: reopenedAppState.dataProvider)
        XCTAssertEqual(homeworkVM.homework.first?.text, "Frissített 2. házi feladat")
    }

    func testOfflineReopenServesCachedDataWithoutReauthRequirement() async {
        let remote = ControllableRemoteProvider()
        let secureStore = InMemorySecureStore()
        let diskCache = PersistentDataCache(rootDirectory: tempDir)
        let apiClient = makeIsolatedAPIClient()
        let school = InstituteItem(code: "minta-gimn", displayName: "Minta Gimnázium")

        let appState = AppState(
            apiClient: apiClient,
            persistentCache: diskCache,
            secureStore: secureStore,
            defaults: defaults,
            liveProviderFactory: { _, _ in remote }
        )
        await appState.activateLiveSession(
            institute: school,
            portalCookies: [StoredCookie(name: "kreta.application", value: "c1", domain: "minta-gimn.e-kreta.hu")]
        )

        // Now simulate offline reopen
        await remote.setMode(.networkOffline)
        let offlineAppState = AppState(
            apiClient: apiClient,
            persistentCache: PersistentDataCache(rootDirectory: tempDir),
            secureStore: secureStore,
            defaults: defaults,
            liveProviderFactory: { _, _ in remote }
        )

        let attendanceVM = AttendanceViewModel()
        await attendanceVM.load(using: offlineAppState.dataProvider)
        XCTAssertNil(attendanceVM.error)
        XCTAssertEqual(attendanceVM.items.count, 1)
        XCTAssertTrue(offlineAppState.isOfflineUsingCache)
        XCTAssertFalse(offlineAppState.reauthRequired)
    }

    func testSignOutClearsKeychainAndDiskCache() async {
        let remote = ControllableRemoteProvider()
        let secureStore = InMemorySecureStore()
        let diskCache = PersistentDataCache(rootDirectory: tempDir)
        let apiClient = makeIsolatedAPIClient()
        let school = InstituteItem(code: "minta-gimn", displayName: "Minta Gimnázium")

        let appState = AppState(
            apiClient: apiClient,
            persistentCache: diskCache,
            secureStore: secureStore,
            defaults: defaults,
            liveProviderFactory: { _, _ in remote }
        )
        await appState.activateLiveSession(
            institute: school,
            portalCookies: [StoredCookie(name: "kreta.application", value: "c1", domain: "minta-gimn.e-kreta.hu")]
        )
        let hadCache = await diskCache.hasAnyCachedData(for: "minta-gimn")
        XCTAssertTrue(hadCache)

        await appState.signOutAndClearCaches()
        XCTAssertFalse(appState.isAuthenticated)
        let hasCacheAfterSignOut = await diskCache.hasAnyCachedData(for: "minta-gimn")
        XCTAssertFalse(hasCacheAfterSignOut)
    }
}
