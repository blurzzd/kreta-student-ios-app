import Foundation
import SwiftUI

/// Global application session, appearance, and authentication state manager.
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

    public let apiClient: KretaAPIClient
    private let secureStore: SecureStore
    private let defaults: UserDefaults

    public init(
        apiClient: KretaAPIClient = KretaAPIClient(),
        secureStore: SecureStore = KeychainStore(),
        defaults: UserDefaults = .standard
    ) {
        self.apiClient = apiClient
        self.secureStore = secureStore
        self.defaults = defaults

        if let savedAppearance = defaults.string(forKey: Self.appearanceKey),
           let pref = AppearancePreference(rawValue: savedAppearance) {
            self.appearance = pref
        } else {
            self.appearance = .system
        }

        if let data = secureStore.load(forKey: Self.sessionKey),
           let restored = try? JSONDecoder().decode(StudentSession.self, from: data) {
            self.session = restored
        }
    }

    public var isAuthenticated: Bool { session != nil }

    public var dataProvider: KretaDataProvider {
        guard let session = session, !session.isDemo else {
            return DemoKretaDataProvider()
        }
        return LiveKretaDataProvider(client: apiClient, studentSession: session)
    }

    public func searchInstitutes(query: String) async throws -> [InstituteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        let data = try await apiClient.fetchData(.searchInstitutes(query: trimmed), studentSession: nil)
        let html = String(data: data, encoding: .utf8) ?? ""
        return HTMLUtilities.parseInstituteSelectorHTML(html)
    }

    public func activateLiveSession(
        institute: InstituteItem,
        portalCookies: [StoredCookie],
        bffCookies: [StoredCookie] = []
    ) async {
        let newSession = StudentSession(
            instituteCode: institute.code,
            instituteName: institute.displayName,
            portalCookies: portalCookies,
            bffCookies: bffCookies,
            isDemo: false
        )
        // Best-effort switch to Ellenorzo student/guardian role if session landed on role chooser
        _ = try? await apiClient.fetchData(.changeRole("Ellenorzo"), studentSession: newSession)
        persist(session: newSession)
    }

    public func enterDemoMode() {
        let demoSession = StudentSession(
            instituteCode: "minta-gimnazium",
            instituteName: "Minta Általános Iskola és Gimnázium",
            isDemo: true
        )
        persist(session: demoSession)
    }

    public func handleSessionExpired() {
        sessionExpiredNotice = true
        signOut()
    }

    public func signOut() {
        session = nil
        secureStore.delete(forKey: Self.sessionKey)
        Task {
            await apiClient.clearCache()
        }
    }

    private func persist(session: StudentSession) {
        self.session = session
        self.sessionExpiredNotice = false
        if let data = try? JSONEncoder().encode(session) {
            try? secureStore.save(data, forKey: Self.sessionKey)
        }
    }
}
