import Foundation
import SwiftUI

/// Global application session, persistent cache coordinator, appearance, and authentication state manager.
@MainActor
public final class AppState: ObservableObject {
    private static let sessionKey = "active_student_session_v1"
    private static let credentialsKey = "saved_student_credentials_v1"
    private static let appearanceKey = "hu.kretastudent.appearance"

    @Published public private(set) var session: StudentSession?
    @Published public var appearance: AppearancePreference {
        didSet {
            defaults.set(appearance.rawValue, forKey: Self.appearanceKey)
        }
    }
    @Published public var sessionExpiredNotice: Bool = false

    /// True when viewing persisted cached data because the KRÉTA session cookie expired;
    /// signing in again refreshes the entire disk cache in place.
    @Published public private(set) var reauthRequired: Bool = false
    @Published public private(set) var isOfflineUsingCache: Bool = false
    @Published public private(set) var isRefreshingCache: Bool = false
    @Published public private(set) var isAutoReauthenticating: Bool = false
    @Published public private(set) var hasSavedAutoLogin: Bool = false
    @Published public private(set) var lastCacheSyncDate: Date?
    @Published public private(set) var refreshGeneration: Int = 0
    @Published public var showReauthSheet: Bool = false

    public let apiClient: KretaAPIClient
    public let persistentCache: PersistentDataCache
    private let secureStore: SecureStore
    private let defaults: UserDefaults
    private let authenticator: any KretaOIDCAuthenticating
    private let liveProviderFactory: @Sendable (KretaAPIClient, StudentSession) -> any KretaDataProvider

    private var activeProvider: (any KretaDataProvider)?
    private var autoReauthTask: Task<Bool, Never>?
    private var autoReauthExhaustedForCurrentExpiry: Bool = false

    public init(
        apiClient: KretaAPIClient = KretaAPIClient(),
        persistentCache: PersistentDataCache = PersistentDataCache(),
        secureStore: SecureStore = KeychainStore(),
        defaults: UserDefaults = .standard,
        authenticator: any KretaOIDCAuthenticating = KretaOIDCAuthenticator(),
        liveProviderFactory: @escaping @Sendable (KretaAPIClient, StudentSession) -> any KretaDataProvider = {
            LiveKretaDataProvider(client: $0, studentSession: $1)
        }
    ) {
        self.apiClient = apiClient
        self.persistentCache = persistentCache
        self.secureStore = secureStore
        self.defaults = defaults
        self.authenticator = authenticator
        self.liveProviderFactory = liveProviderFactory

        if let savedAppearance = defaults.string(forKey: Self.appearanceKey),
           let pref = AppearancePreference(rawValue: savedAppearance) {
            self.appearance = pref
        } else {
            self.appearance = .system
        }

        if let data = secureStore.load(forKey: Self.sessionKey),
           let restored = try? JSONDecoder().decode(StudentSession.self, from: data) {
            self.session = restored
            self.activeProvider = buildProvider(for: restored)
            if !restored.isDemo {
                if let savedCreds = loadSavedCredentials(), savedCreds.instituteCode == restored.instituteCode {
                    self.hasSavedAutoLogin = true
                }
                let code = restored.instituteCode
                let restoredProvider = self.activeProvider
                let instName = restored.instituteName
                Task { [weak self] in
                    guard let self else { return }
                    let syncedAt = await self.persistentCache.lastSyncedAt(for: code)
                    if self.session?.instituteCode == code {
                        self.lastCacheSyncDate = syncedAt
                        if let provider = restoredProvider {
                            await self.hydrateWidgetSnapshotFromCache(using: provider, instituteName: instName)
                        }
                    }
                }
            }
        }
    }

    public var isAuthenticated: Bool { session != nil }

    public var currentInstituteItem: InstituteItem? {
        guard let session, !session.isDemo else { return nil }
        return InstituteItem(code: session.instituteCode, displayName: session.instituteName)
    }

    public var dataProvider: any KretaDataProvider {
        if let activeProvider {
            return activeProvider
        }
        let built = buildProvider(for: session)
        activeProvider = built
        return built
    }

    public func searchInstitutes(query: String) async throws -> [InstituteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        let data = try await apiClient.fetchData(.searchInstitutes(query: trimmed), studentSession: nil)
        let html = String(data: data, encoding: .utf8) ?? ""
        return HTMLUtilities.parseInstituteSelectorHTML(html)
    }

    /// Signs in natively with KRÉTA student credentials via the official OIDC flow,
    /// optionally saving credentials in Apple's iOS Keychain for automatic background session renewal.
    public func signInWithCredentials(
        institute: InstituteItem,
        username: String,
        password: String,
        rememberForAutoLogin: Bool = true,
        now: Date = Date()
    ) async throws {
        let result = try await authenticator.authenticate(
            instituteCode: institute.code,
            username: username,
            password: password
        )

        if rememberForAutoLogin {
            let creds = StoredCredentials(
                instituteCode: institute.code,
                instituteName: institute.displayName,
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            saveCredentials(creds)
        } else {
            clearSavedCredentials()
        }

        autoReauthExhaustedForCurrentExpiry = false
        await activateLiveSession(
            institute: institute,
            portalCookies: result.portalCookies,
            bffCookies: result.bffCookies,
            now: now
        )
    }

    /// Attempts silent background re-authentication using Keychain-stored credentials when
    /// KRÉTA's 45-minute session cookie expires. Returns true if session + cache were renewed.
    @discardableResult
    public func attemptAutomaticReauthentication(now: Date = Date()) async -> Bool {
        if let existingTask = autoReauthTask {
            return await existingTask.value
        }

        guard let currentSession = session,
              !currentSession.isDemo,
              let creds = loadSavedCredentials(),
              creds.instituteCode == currentSession.instituteCode else {
            return false
        }

        let auth = authenticator
        let task = Task<Bool, Never> { @MainActor [weak self] in
            guard let self else { return false }
            self.isAutoReauthenticating = true
            defer {
                self.isAutoReauthenticating = false
                self.autoReauthTask = nil
            }

            do {
                let result = try await auth.authenticate(
                    instituteCode: creds.instituteCode,
                    username: creds.username,
                    password: creds.password
                )
                self.autoReauthExhaustedForCurrentExpiry = false
                await self.activateLiveSession(
                    institute: InstituteItem(code: creds.instituteCode, displayName: creds.instituteName),
                    portalCookies: result.portalCookies,
                    bffCookies: result.bffCookies,
                    now: now
                )
                return true
            } catch let authError as OIDCAuthError {
                switch authError {
                case .invalidCredentials:
                    // Lockout protection: wipe stale password immediately after 1 failed attempt
                    self.clearSavedCredentials()
                    self.autoReauthExhaustedForCurrentExpiry = true
                    self.reauthRequired = true
                    self.isOfflineUsingCache = false
                case .requiresInteractiveWebLogin, .unexpectedResponse:
                    self.autoReauthExhaustedForCurrentExpiry = true
                    self.reauthRequired = true
                    self.isOfflineUsingCache = false
                case .networkFailure:
                    self.isOfflineUsingCache = true
                }
                return false
            } catch {
                self.isOfflineUsingCache = true
                return false
            }
        }

        autoReauthTask = task
        return await task.value
    }

    public func clearSavedCredentials() {
        secureStore.delete(forKey: Self.credentialsKey)
        if hasSavedAutoLogin {
            hasSavedAutoLogin = false
        }
    }

    /// Activates a newly authenticated live KRÉTA session (either initial login or re-authentication)
    /// and immediately refreshes the persistent disk cache across all student features.
    public func activateLiveSession(
        institute: InstituteItem,
        portalCookies: [StoredCookie],
        bffCookies: [StoredCookie] = [],
        now: Date = Date()
    ) async {
        let previousLiveInstitute = (session?.isDemo == false) ? session?.instituteCode : nil
        if previousLiveInstitute != institute.code {
            await persistentCache.clearAll()
            lastCacheSyncDate = nil
            if let saved = loadSavedCredentials(), saved.instituteCode != institute.code {
                clearSavedCredentials()
            }
        }

        await apiClient.clearCache()

        let newSession = StudentSession(
            instituteCode: institute.code,
            instituteName: institute.displayName,
            portalCookies: portalCookies,
            bffCookies: bffCookies,
            isDemo: false
        )

        // Best-effort switch to Ellenorzo student/guardian role if session landed on role chooser
        _ = try? await apiClient.fetchData(.changeRole("Ellenorzo"), studentSession: newSession)

        autoReauthExhaustedForCurrentExpiry = false
        reauthRequired = false
        isOfflineUsingCache = false
        showReauthSheet = false
        persist(session: newSession)

        await refreshAllCaches(now: now)
    }

    /// Forces a live sync of every core student dataset into `PersistentDataCache`
    /// and notifies all active views to display the updated data.
    public func refreshAllCaches(now: Date = Date()) async {
        guard let currentSession = session, !currentSession.isDemo else { return }

        if let caching = activeProvider as? CachingKretaDataProvider {
            await caching.resetSessionExpirationProbe()
        }
        await apiClient.clearCache()

        isRefreshingCache = true
        defer { isRefreshingCache = false }

        let provider = dataProvider

        let monday = KretaDateParser.mondayOfWeek(containing: now)
        let cal = Calendar(identifier: .gregorian)
        let friday = cal.date(byAdding: .day, value: 5, to: monday) ?? now
        let nextMonday = cal.date(byAdding: .weekOfYear, value: 1, to: monday) ?? monday
        let nextFriday = cal.date(byAdding: .day, value: 5, to: nextMonday) ?? nextMonday

        async let profileTask: StudentProfile? = try? provider.loadProfile()
        async let weeksTask: [SchoolWeek]? = try? provider.loadSchoolWeeks()
        async let currentTimetableTask: [TimetableLesson]? = try? provider.loadTimetable(start: monday, end: friday)
        async let nextTimetableTask: [TimetableLesson]? = try? provider.loadTimetable(start: nextMonday, end: nextFriday)
        async let subjectsTask: [SubjectGradeSummary]? = try? provider.loadSubjectSummaries()
        async let homeworkTask: [HomeworkItem]? = try? provider.loadHomework()
        async let examsTask: [AnnouncedExam]? = try? provider.loadAnnouncedExams()
        async let absencesTask: [AbsenceItem]? = try? provider.loadAbsences()
        async let notesTask: [TeacherNote]? = try? provider.loadTeacherNotes()
        async let noticeboardTask: [NoticeboardEntry]? = try? provider.loadNoticeboard()
        async let inboxTask: [InboxMessage]? = try? provider.loadInboxMessages()

        let (resolvedProfile, _, resolvedCurrentWeek, resolvedNextWeek, resolvedSubjects, resolvedHW, resolvedExams, _, _, _, _) = await (
            profileTask,
            weeksTask,
            currentTimetableTask,
            nextTimetableTask,
            subjectsTask,
            homeworkTask,
            examsTask,
            absencesTask,
            notesTask,
            noticeboardTask,
            inboxTask
        )

        let combinedLessons = (resolvedCurrentWeek ?? []) + (resolvedNextWeek ?? [])
        let mappedLessons: [WidgetLesson] = combinedLessons.compactMap { lesson in
            guard let start = lesson.startDate, let end = lesson.endDate else { return nil }
            return WidgetLesson(
                id: lesson.id,
                subject: lesson.displaySubject,
                classroom: lesson.classroom,
                teacherName: lesson.teacherName,
                periodNumber: lesson.periodNumber,
                startDate: start,
                endDate: end,
                isCancelled: lesson.state == .cancelled,
                isSubstituted: lesson.isSubstituted,
                hasExam: lesson.hasAnnouncedExam,
                hasHomework: lesson.hasHomework
            )
        }
        if resolvedProfile != nil || !mappedLessons.isEmpty || resolvedSubjects != nil {
            let fullName = resolvedProfile?.displayName ?? ""
            let parts = fullName.split(separator: " ")
            let firstName = parts.count >= 2 ? String(parts.last ?? "") : fullName
            let avg = resolvedSubjects.flatMap { GradeCalculator.overallAverage(for: $0) }
            let hwItems = (resolvedHW ?? []).prefix(5).map {
                WidgetHomework(id: $0.id, subject: $0.subjectName, text: $0.text, deadline: $0.deadline)
            }
            let examItems = (resolvedExams ?? []).prefix(4).map {
                WidgetExam(id: $0.id, subject: $0.subjectName, title: $0.title ?? $0.modeName ?? $0.subjectName, date: $0.examDate)
            }
            WidgetSnapshotStore.shared.mutate { snap in
                if !firstName.isEmpty { snap.studentFirstName = firstName }
                snap.instituteName = currentSession.instituteName
                if let avg { snap.overallAverage = avg }
                if !mappedLessons.isEmpty { snap.lessons = mappedLessons }
                if resolvedHW != nil { snap.upcomingHomework = hwItems }
                if resolvedExams != nil { snap.upcomingExams = examItems }
                snap.isDemoMode = false
            }
        }

        if let subjects = resolvedSubjects, !reauthRequired {
            let maxConcurrency = 4
            await withTaskGroup(of: Void.self) { group in
                var iterator = subjects.makeIterator()
                for _ in 0..<min(maxConcurrency, subjects.count) {
                    if let subject = iterator.next() {
                        group.addTask {
                            _ = try? await provider.loadSubjectEvaluations(
                                subjectId: subject.subjectId,
                                subjectName: subject.subjectName
                            )
                        }
                    }
                }
                while await group.next() != nil {
                    if let nextSubject = iterator.next() {
                        group.addTask {
                            _ = try? await provider.loadSubjectEvaluations(
                                subjectId: nextSubject.subjectId,
                                subjectName: nextSubject.subjectName
                            )
                        }
                    }
                }
            }
            let validIDs = Set(subjects.map(\.subjectId))
            await persistentCache.pruneOrphanedSubjectEvaluations(
                keepingSubjectIDs: validIDs,
                for: currentSession.instituteCode
            )
        }

        if let synced = await persistentCache.lastSyncedAt(for: currentSession.instituteCode) {
            lastCacheSyncDate = synced
        }

        refreshGeneration &+= 1
    }

    public func presentReauthentication() {
        guard currentInstituteItem != nil else {
            handleSessionExpired()
            return
        }
        showReauthSheet = true
    }

    public func enterDemoMode() {
        let demoSession = StudentSession(
            instituteCode: "minta-gimnazium",
            instituteName: "Minta Általános Iskola és Gimnázium",
            isDemo: true
        )
        reauthRequired = false
        isOfflineUsingCache = false
        showReauthSheet = false
        persist(session: demoSession)
        refreshGeneration &+= 1
    }

    public func handleSessionExpired() {
        guard let currentSession = session, !currentSession.isDemo else {
            sessionExpiredNotice = true
            signOut()
            return
        }

        let code = currentSession.instituteCode
        Task { [weak self] in
            guard let self else { return }
            if await self.persistentCache.hasAnyCachedData(for: code) {
                self.reauthRequired = true
                self.isOfflineUsingCache = false
            } else {
                self.sessionExpiredNotice = true
                self.signOut()
            }
        }
    }

    public func signOut() {
        let client = apiClient
        let disk = persistentCache
        resetSessionState()
        Task {
            await client.clearCache()
            await disk.clearAll()
        }
    }

    /// Async variant of `signOut()` awaiting full in-memory and disk cache wipe (useful in deterministic tests).
    public func signOutAndClearCaches() async {
        resetSessionState()
        await apiClient.clearCache()
        await persistentCache.clearAll()
    }

    // MARK: - Helpers

    private func resetSessionState() {
        autoReauthTask?.cancel()
        autoReauthTask = nil
        autoReauthExhaustedForCurrentExpiry = false
        session = nil
        activeProvider = nil
        reauthRequired = false
        isOfflineUsingCache = false
        isRefreshingCache = false
        isAutoReauthenticating = false
        hasSavedAutoLogin = false
        lastCacheSyncDate = nil
        showReauthSheet = false
        secureStore.delete(forKey: Self.sessionKey)
        secureStore.delete(forKey: Self.credentialsKey)
        WidgetSnapshotStore.shared.clear()
    }

    private func saveCredentials(_ credentials: StoredCredentials) {
        if let data = try? JSONEncoder().encode(credentials) {
            try? secureStore.save(data, forKey: Self.credentialsKey)
            hasSavedAutoLogin = true
        }
    }

    private func loadSavedCredentials() -> StoredCredentials? {
        guard let data = secureStore.load(forKey: Self.credentialsKey) else { return nil }
        return try? JSONDecoder().decode(StoredCredentials.self, from: data)
    }

    private func persist(session: StudentSession) {
        self.session = session
        self.sessionExpiredNotice = false
        self.activeProvider = buildProvider(for: session)
        if let data = try? JSONEncoder().encode(session) {
            try? secureStore.save(data, forKey: Self.sessionKey)
        }
    }

    private func hydrateWidgetSnapshotFromCache(using provider: any KretaDataProvider, instituteName: String) async {
        let now = Date()
        let monday = KretaDateParser.mondayOfWeek(containing: now)
        let cal = KretaDateParser.budapestCalendar
        let friday = cal.date(byAdding: .day, value: 5, to: monday) ?? now
        let nextMonday = cal.date(byAdding: .weekOfYear, value: 1, to: monday) ?? monday
        let nextFriday = cal.date(byAdding: .day, value: 5, to: nextMonday) ?? nextMonday

        let profile = await provider.cachedProfile()
        let currentWeek = await provider.cachedTimetable(start: monday, end: friday) ?? []
        let nextWeek = await provider.cachedTimetable(start: nextMonday, end: nextFriday) ?? []
        let subjects = await provider.cachedSubjectSummaries()
        let hw = await provider.cachedHomework()
        let exams = await provider.cachedAnnouncedExams()

        let mappedLessons: [WidgetLesson] = (currentWeek + nextWeek).compactMap { lesson in
            guard let start = lesson.startDate, let end = lesson.endDate else { return nil }
            return WidgetLesson(
                id: lesson.id,
                subject: lesson.displaySubject,
                classroom: lesson.classroom,
                teacherName: lesson.teacherName,
                periodNumber: lesson.periodNumber,
                startDate: start,
                endDate: end,
                isCancelled: lesson.state == .cancelled,
                isSubstituted: lesson.isSubstituted,
                hasExam: lesson.hasAnnouncedExam,
                hasHomework: lesson.hasHomework
            )
        }

        guard profile != nil || !mappedLessons.isEmpty || subjects != nil else { return }

        let fullName = profile?.displayName ?? ""
        let parts = fullName.split(separator: " ")
        let firstName = parts.count >= 2 ? String(parts.last ?? "") : fullName
        let avg = subjects.flatMap { GradeCalculator.overallAverage(for: $0) }
        let hwItems = (hw ?? []).prefix(5).map {
            WidgetHomework(id: $0.id, subject: $0.subjectName, text: $0.text, deadline: $0.deadline)
        }
        let examItems = (exams ?? []).prefix(4).map {
            WidgetExam(id: $0.id, subject: $0.subjectName, title: $0.title ?? $0.modeName ?? $0.subjectName, date: $0.examDate)
        }

        WidgetSnapshotStore.shared.mutate { snap in
            if !firstName.isEmpty { snap.studentFirstName = firstName }
            snap.instituteName = instituteName
            if let avg { snap.overallAverage = avg }
            if !mappedLessons.isEmpty { snap.lessons = mappedLessons }
            if hw != nil { snap.upcomingHomework = hwItems }
            if exams != nil { snap.upcomingExams = examItems }
            snap.isDemoMode = false
        }
    }

    private func recordLiveSyncSuccess(_ syncedDate: Date, forInstitute expectedCode: String) {
        guard session?.instituteCode == expectedCode else { return }
        if lastCacheSyncDate == nil || syncedDate.timeIntervalSince(lastCacheSyncDate!) >= 5.0 {
            lastCacheSyncDate = syncedDate
        }
        if reauthRequired {
            reauthRequired = false
        }
        if isOfflineUsingCache {
            isOfflineUsingCache = false
        }
    }

    private func recordSessionExpired(servedFromCache: Bool, forInstitute expectedCode: String) {
        guard session?.instituteCode == expectedCode else { return }

        if hasSavedAutoLogin && !autoReauthExhaustedForCurrentExpiry {
            Task { [weak self] in
                await self?.attemptAutomaticReauthentication()
            }
            return
        }

        if servedFromCache {
            if !reauthRequired {
                reauthRequired = true
            }
            if isOfflineUsingCache {
                isOfflineUsingCache = false
            }
        } else {
            handleSessionExpired()
        }
    }

    private func recordOfflineFallback(forInstitute expectedCode: String) {
        guard session?.instituteCode == expectedCode else { return }
        if !reauthRequired && !isOfflineUsingCache {
            isOfflineUsingCache = true
        }
    }

    private func buildProvider(for session: StudentSession?) -> any KretaDataProvider {
        guard let session, !session.isDemo else {
            return DemoKretaDataProvider()
        }
        let upstream = liveProviderFactory(apiClient, session)
        let expectedCode = session.instituteCode

        return CachingKretaDataProvider(
            upstream: upstream,
            cache: persistentCache,
            instituteCode: expectedCode,
            onLiveSyncSuccess: { [weak self] syncedDate in
                await self?.recordLiveSyncSuccess(syncedDate, forInstitute: expectedCode)
            },
            onSessionExpired: { [weak self] servedFromCache in
                await self?.recordSessionExpired(servedFromCache: servedFromCache, forInstitute: expectedCode)
            },
            onOfflineFallback: { [weak self] in
                await self?.recordOfflineFallback(forInstitute: expectedCode)
            }
        )
    }
}
