import XCTest
@testable import KretaStudent

// MARK: - Mock OIDC URLProtocol (Simulates idp.e-kreta.hu + <institute>.e-kreta.hu)

private final class MockOIDCProtocol: URLProtocol {
    enum Scenario: Sendable {
        case happyPath
        case invalidPassword
        case captchaChallenge
    }

    nonisolated(unsafe) static var scenario: Scenario = .happyPath

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let host = url.host?.lowercased() ?? ""
        let path = url.path.lowercased()
        let method = (request.httpMethod ?? "GET").uppercased()

        func respond(status: Int, headers: [String: String] = [:], body: String = "") {
            let resp = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers)!
            client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
            if let data = body.data(using: .utf8), !data.isEmpty {
                client?.urlProtocol(self, didLoad: data)
            }
            client?.urlProtocolDidFinishLoading(self)
        }

        // 1. Portal entry: GET https://minta-gimn.e-kreta.hu/ -> 302 to IDP authorize
        if host == "minta-gimn.e-kreta.hu" && method == "GET" && (path == "/" || path.isEmpty) {
            respond(
                status: 302,
                headers: [
                    "Location": "https://idp.e-kreta.hu/connect/authorize?client_id=kreta-web&institute_code=minta-gimn",
                    "Set-Cookie": "OpenIdConnect.nonce.test=abc; Path=/; Secure; HttpOnly"
                ]
            )
            return
        }

        // 2. IDP authorize -> 302 to Account/Login
        if host == "idp.e-kreta.hu" && method == "GET" && path == "/connect/authorize" {
            respond(
                status: 302,
                headers: ["Location": "https://idp.e-kreta.hu/Account/Login?ReturnUrl=%2Fconnect%2Fauthorize%2Fcallback%3Fclient_id%3Dkreta-web"]
            )
            return
        }

        // 3. IDP Account/Login GET -> returns HTML with __RequestVerificationToken
        if host == "idp.e-kreta.hu" && method == "GET" && path == "/account/login" {
            if Self.scenario == .captchaChallenge {
                respond(
                    status: 200,
                    headers: ["Content-Type": "text/html"],
                    body: #"<html><body><form action="/account/login"><div class="g-recaptcha"></div></form></body></html>"#
                )
                return
            }
            let html = """
            <html><body>
            <!-- harmless script comment mentioning captcha or authenticator -->
            <form method="post" action="/account/login">
                <input type="hidden" name="ReturnUrl" value="/connect/authorize/callback?client_id=kreta-web" />
                <input type="hidden" name="IsTemporaryLogin" value="False" />
                <input name="__RequestVerificationToken" type="hidden" value="CfDJ8_csrf_tok_1234567890abcdef" />
            </form>
            </body></html>
            """
            respond(
                status: 200,
                headers: [
                    "Content-Type": "text/html",
                    "Set-Cookie": "idp.antiforgery=anti1; Path=/; Secure; HttpOnly"
                ],
                body: html
            )
            return
        }

        // 4. IDP Account/Login POST -> validates credentials & required InstituteLogin + Origin
        if host == "idp.e-kreta.hu" && method == "POST" && path == "/account/login" {
            if Self.scenario == .invalidPassword {
                respond(
                    status: 200,
                    headers: ["Content-Type": "text/html"],
                    body: #"<html><body><div class="validation-summary-errors">Hibás felhasználónév vagy jelszó</div></body></html>"#
                )
                return
            }
            let origin = request.value(forHTTPHeaderField: "Origin") ?? ""
            var bodyData = request.httpBody
            if bodyData == nil, let stream = request.httpBodyStream {
                stream.open()
                var collected = Data()
                var buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable {
                    let read = stream.read(&buffer, maxLength: buffer.count)
                    if read > 0 { collected.append(buffer, count: read) } else { break }
                }
                stream.close()
                bodyData = collected
            }
            let bodyStr = bodyData.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            guard origin == "https://idp.e-kreta.hu",
                  bodyStr.contains("loginType=InstituteLogin"),
                  bodyStr.contains("ClientId=") else {
                respond(
                    status: 200,
                    headers: ["Content-Type": "text/html"],
                    body: #"<html><body>Missing InstituteLogin or Origin</body></html>"#
                )
                return
            }
            respond(
                status: 302,
                headers: [
                    "Location": "/connect/authorize/callback?client_id=kreta-web",
                    "Set-Cookie": "idp.application=sso_cookie_ok; Path=/; Secure; HttpOnly"
                ]
            )
            return
        }

        // 5. IDP authorize/callback -> returns auto-submit form_post to tenant portal
        if host == "idp.e-kreta.hu" && method == "GET" && path == "/connect/authorize/callback" {
            let html = """
            <html><body>
            <form method="post" action="https://minta-gimn.e-kreta.hu/">
                <input type="hidden" name="code" value="auth_code_xyz" />
                <input type="hidden" name="scope" value="openid profile" />
                <input type="hidden" name="state" value="state_999" />
                <input type="hidden" name="session_state" value="sess_888" />
            </form>
            </body></html>
            """
            respond(status: 200, headers: ["Content-Type": "text/html"], body: html)
            return
        }

        // 6. Tenant portal POST callback -> issues kreta.application cookie!
        if host == "minta-gimn.e-kreta.hu" && method == "POST" && (path == "/" || path.isEmpty) {
            respond(
                status: 302,
                headers: [
                    "Location": "/Intezmeny/Faliujsag",
                    "Set-Cookie": "kreta.application=fresh_live_cookie_v2; Path=/; Secure; HttpOnly"
                ]
            )
            return
        }

        // 7. ChangeRole("Ellenorzo") refreshes kreta.application with active role context
        if host == "minta-gimn.e-kreta.hu" && method == "POST" && path.contains("changerole") {
            respond(
                status: 200,
                headers: [
                    "Content-Type": "application/json",
                    "Set-Cookie": "kreta.application=fresh_ellenorzo_cookie_v3; Path=/; Secure; HttpOnly"
                ],
                body: #"{"Url":"/Intezmeny/Faliujsag","Success":true}"#
            )
            return
        }

        // 8. Tenant portal landing / BFF best-effort
        respond(
            status: 200,
            headers: ["Content-Type": "application/json"],
            body: #"{"Url":"/Intezmeny/Faliujsag","Success":true}"#
        )
    }

    override func stopLoading() {}
}

// MARK: - In-Memory Test Doubles

private final class AutoLoginMemorySecureStore: SecureStore, @unchecked Sendable {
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

private actor StubAuthenticator: KretaOIDCAuthenticating {
    var resultToReturn: Result<OIDCAuthResult, OIDCAuthError> = .success(
        OIDCAuthResult(
            portalCookies: [StoredCookie(name: "kreta.application", value: "cookie-auto-v2", domain: "minta-gimn.e-kreta.hu")]
        )
    )
    var callCount: Int = 0

    func setResult(_ next: Result<OIDCAuthResult, OIDCAuthError>) {
        resultToReturn = next
    }

    func authenticate(instituteCode: String, username: String, password: String) async throws -> OIDCAuthResult {
        callCount += 1
        switch resultToReturn {
        case .success(let res): return res
        case .failure(let err): throw err
        }
    }
}

private actor ExpirableRemoteProvider: KretaDataProvider {
    var expired: Bool = false
    var studentName: String = "Kovács Anna"

    func setExpired(_ flag: Bool) { expired = flag }
    func setStudentName(_ name: String) { studentName = name }

    func loadProfile() async throws -> StudentProfile {
        if expired { throw KretaError.sessionExpired }
        return StudentProfile(
            displayName: studentName,
            institutionName: "Minta Gimnázium",
            instituteCode: "minta-gimn",
            sessionRemainingSeconds: 2700,
            isDemoMode: false
        )
    }

    func loadMaintenanceWarning() async -> MaintenanceWarning { MaintenanceWarning() }
    func loadSchoolWeeks() async throws -> [SchoolWeek] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadTimetable(start: Date, end: Date) async throws -> [TimetableLesson] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadSubjectSummaries() async throws -> [SubjectGradeSummary] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadSubjectEvaluations(subjectId: Int, subjectName: String) async throws -> [EvaluationItem] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadHomework() async throws -> [HomeworkItem] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadAnnouncedExams() async throws -> [AnnouncedExam] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadAbsences() async throws -> [AbsenceItem] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadTeacherNotes() async throws -> [TeacherNote] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadNoticeboard() async throws -> [NoticeboardEntry] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
    func loadInboxMessages() async throws -> [InboxMessage] {
        if expired { throw KretaError.sessionExpired }
        return []
    }
}

// MARK: - Tests

@MainActor
final class AutoLoginTests: XCTestCase {
    private var tempDir: URL!
    private var defaultsSuiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KretaAutoLoginTests-\(UUID().uuidString)", isDirectory: true)
        defaultsSuiteName = "hu.kretastudent.tests.autologin.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: defaultsSuiteName)!
        MockOIDCProtocol.scenario = .happyPath
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        super.tearDown()
    }

    private func makeIsolatedAPIClient() -> KretaAPIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockOIDCProtocol.self]
        return KretaAPIClient(session: URLSession(configuration: config))
    }

    func testHeadlessOIDCAuthenticatorCompletesHappyPath() async throws {
        MockOIDCProtocol.scenario = .happyPath
        let auth = KretaOIDCAuthenticator(protocolClasses: [MockOIDCProtocol.self])
        let result = try await auth.authenticate(
            instituteCode: "minta-gimn",
            username: "71234567890",
            password: "TestPassword+123!"
        )
        XCTAssertTrue(result.portalCookies.contains(where: { $0.name == "kreta.application" && $0.value == "fresh_ellenorzo_cookie_v3" }))
    }

    func testHeadlessOIDCAuthenticatorDetectsInvalidCredentials() async {
        MockOIDCProtocol.scenario = .invalidPassword
        let auth = KretaOIDCAuthenticator(protocolClasses: [MockOIDCProtocol.self])
        do {
            _ = try await auth.authenticate(
                instituteCode: "minta-gimn",
                username: "71234567890",
                password: "WrongPassword"
            )
            XCTFail("Expected invalidCredentials error")
        } catch let error as OIDCAuthError {
            XCTAssertEqual(error, .invalidCredentials)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testHeadlessOIDCAuthenticatorDetectsCaptchaAndRequiresWebLogin() async {
        MockOIDCProtocol.scenario = .captchaChallenge
        let auth = KretaOIDCAuthenticator(protocolClasses: [MockOIDCProtocol.self])
        do {
            _ = try await auth.authenticate(
                instituteCode: "minta-gimn",
                username: "71234567890",
                password: "TestPassword123"
            )
            XCTFail("Expected requiresInteractiveWebLogin error")
        } catch let error as OIDCAuthError {
            XCTAssertEqual(error, .requiresInteractiveWebLogin)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testAutomaticBackgroundReauthRenewsExpiredSessionAndRefreshesCache() async throws {
        let store = AutoLoginMemorySecureStore()
        let diskCache = PersistentDataCache(rootDirectory: tempDir)
        let auth = StubAuthenticator()
        let remote = ExpirableRemoteProvider()
        let school = InstituteItem(code: "minta-gimn", displayName: "Minta Gimnázium")

        let appState = AppState(
            apiClient: makeIsolatedAPIClient(),
            persistentCache: diskCache,
            secureStore: store,
            defaults: defaults,
            authenticator: auth,
            liveProviderFactory: { _, _ in remote }
        )

        // 1. User logs in once with "Keep me signed in"
        try await appState.signInWithCredentials(
            institute: school,
            username: "71234567890",
            password: "SecretPassword!",
            rememberForAutoLogin: true
        )
        XCTAssertTrue(appState.isAuthenticated)
        XCTAssertTrue(appState.hasSavedAutoLogin)

        // 2. Simulate reopening later after session expired and remote data updated
        await remote.setStudentName("Kovács Anna (Friss)")
        await remote.setExpired(false)

        let renewed = await appState.attemptAutomaticReauthentication()
        XCTAssertTrue(renewed)
        XCTAssertFalse(appState.reauthRequired)

        let cachedProfile = await appState.dataProvider.cachedProfile()
        XCTAssertEqual(cachedProfile?.displayName, "Kovács Anna (Friss)")

        // 3. Sign out wipes session, saved Keychain credentials, AND disk cache
        await appState.signOutAndClearCaches()
        XCTAssertFalse(appState.isAuthenticated)
        XCTAssertFalse(appState.hasSavedAutoLogin)
        let hasCache = await diskCache.hasAnyCachedData(for: "minta-gimn")
        XCTAssertFalse(hasCache)
    }

    func testInvalidCredentialsDuringAutoReauthWipesKeychainToPreventLockout() async throws {
        let store = AutoLoginMemorySecureStore()
        let diskCache = PersistentDataCache(rootDirectory: tempDir)
        let auth = StubAuthenticator()
        let remote = ExpirableRemoteProvider()
        let school = InstituteItem(code: "minta-gimn", displayName: "Minta Gimnázium")

        let appState = AppState(
            apiClient: makeIsolatedAPIClient(),
            persistentCache: diskCache,
            secureStore: store,
            defaults: defaults,
            authenticator: auth,
            liveProviderFactory: { _, _ in remote }
        )

        try await appState.signInWithCredentials(
            institute: school,
            username: "71234567890",
            password: "OldPassword!",
            rememberForAutoLogin: true
        )
        XCTAssertTrue(appState.hasSavedAutoLogin)

        // User changed their password on the KRÉTA website -> auto-reauth gets .invalidCredentials
        await auth.setResult(.failure(.invalidCredentials))

        let renewed = await appState.attemptAutomaticReauthentication()
        XCTAssertFalse(renewed)
        XCTAssertFalse(appState.hasSavedAutoLogin, "Saved credentials must be wiped after invalidCredentials to prevent account lockout")
        XCTAssertTrue(appState.reauthRequired)
    }
}
