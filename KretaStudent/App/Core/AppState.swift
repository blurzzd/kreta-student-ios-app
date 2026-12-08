import Foundation
import SwiftUI

/// Global application session, persistent cache coordinator, appearance, and authentication state manager.
@MainActor
public final class AppState: ObservableObject {
    private static let sessionKey = "active_student_session_v1"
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
    @Published public private(set) var lastCacheSyncDate: Date?
    @Published public private(set) var refreshGeneration: Int = 0
    @Published public var showReauthSheet: Bool = false

    public let apiClient: KretaAPIClient
    public let persistentCache: PersistentDataCache
    private let secureStore: SecureStore
    private let defaults: UserDefaults
    private let liveProviderFactory: @Sendable (KretaAPIClient, StudentSession) -> any KretaDataProvider

    private var activeProvider: (any KretaDataProvider)?

    public init(
        apiClient: KretaAPIClient = KretaAPIClient(),
        persistentCache: PersistentDataCache = PersistentDataCache(),
        secureStore: SecureStore = KeychainStore(),
        defaults: UserDefaults = .standard,
        liveProviderFactory: @escaping @Sendable (KretaAPIClient, StudentSession) -> any KretaDataProvider = {
            LiveKretaDataProvider(client: $0, studentSession: $1)
        }
    ) {
        self.apiClient = apiClient
        self.persistentCache = persistentCache
        self.secureStore = secureStore
        self.defaults = defaults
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
                let code = restored.instituteCode
                Task { [weak self] in
                    guard let self else { return }
                    let syncedAt = await self.persistentCache.lastSyncedAt(for: code)
                    if self.session?.instituteCode == code {
                        self.lastCacheSyncDate = syncedAt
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

        let (_, _, _, _, resolvedSubjects, _, _, _, _, _, _) = await (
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
        session = nil
        activeProvider = nil
        reauthRequired = false
        isOfflineUsingCache = false
        isRefreshingCache = false
        lastCacheSyncDate = nil
        showReauthSheet = false
        secureStore.delete(forKey: Self.sessionKey)
    }

    private func persist(session: StudentSession) {
        self.session = session
        self.sessionExpiredNotice = false
        self.activeProvider = buildProvider(for: session)
        if let data = try? JSONEncoder().encode(session) {
            try? secureStore.save(data, forKey: Self.sessionKey)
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
