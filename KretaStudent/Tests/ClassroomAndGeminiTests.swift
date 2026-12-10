import XCTest
@testable import KretaStudent

private final class MockClassroomGeminiProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (status, data) = Self.handler?(request) ?? (500, Data())
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://classroom.googleapis.com")!,
            statusCode: status,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class ClassroomMemorySecureStore: SecureStore, @unchecked Sendable {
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

final class ClassroomAndGeminiTests: XCTestCase {
    private func makeMockSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockClassroomGeminiProtocol.self]
        return URLSession(configuration: config)
    }

    override func tearDown() {
        MockClassroomGeminiProtocol.handler = nil
        super.tearDown()
    }

    func testGoogleClassroomClientFetchesCoursesCourseWorkAndSubmissions() async throws {
        MockClassroomGeminiProtocol.handler = { req in
            let path = req.url?.path ?? ""
            let auth = req.value(forHTTPHeaderField: "Authorization") ?? ""
            guard auth == "Bearer ya29.valid_token" else {
                return (401, Data())
            }

            if path == "/v1/courses" {
                let json = """
                {
                  "courses": [
                    { "id": "c1", "name": "Matematika 11.A", "courseState": "ACTIVE" }
                  ]
                }
                """
                return (200, Data(json.utf8))
            }
            if path == "/v1/courses/c1/courseWork" {
                let json = """
                {
                  "courseWork": [
                    {
                      "id": "w1",
                      "title": "Függvények gyakorló",
                      "description": "Oldd meg az 1-5 feladatokat",
                      "dueDate": { "year": 2026, "month": 12, "day": 14 },
                      "dueTime": { "hours": 18, "minutes": 0 },
                      "maxPoints": 20,
                      "alternateLink": "https://classroom.google.com/c/c1/a/w1"
                    },
                    {
                      "id": "w2",
                      "title": "Régebbi leadott házi",
                      "dueDate": { "year": 2026, "month": 12, "day": 10 }
                    }
                  ]
                }
                """
                return (200, Data(json.utf8))
            }
            if path == "/v1/courses/c1/courseWork/-/studentSubmissions" {
                let json = """
                {
                  "studentSubmissions": [
                    { "courseWorkId": "w2", "state": "TURNED_IN" }
                  ]
                }
                """
                return (200, Data(json.utf8))
            }
            return (404, Data())
        }

        let client = GoogleClassroomClient(session: makeMockSession())
        let result = try await client.fetchCoursesAndAssignments(credential: "Bearer ya29.valid_token")

        XCTAssertEqual(result.courses.count, 1)
        XCTAssertEqual(result.assignments.count, 2)
        // Pending assignment sorted ahead of turned-in assignment
        XCTAssertEqual(result.assignments[0].id, "w1")
        XCTAssertFalse(result.assignments[0].isTurnedIn)
        XCTAssertNotNil(result.assignments[0].dueDate)
        XCTAssertEqual(result.assignments[0].maxPoints, 20)
        XCTAssertEqual(result.assignments[1].id, "w2")
        XCTAssertTrue(result.assignments[1].isTurnedIn)
    }

    func testGoogleClassroomClientFlagsPublicAPIKeyRequiringOAuth() async {
        MockClassroomGeminiProtocol.handler = { _ in (401, Data()) }
        let client = GoogleClassroomClient(session: makeMockSession())
        do {
            _ = try await client.fetchCoursesAndAssignments(credential: "AIzaSyPublicApiKeyOnly")
            XCTFail("Expected oauthTokenRequired error")
        } catch let err as GoogleClassroomError {
            XCTAssertEqual(err, .oauthTokenRequired)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testGeminiDeadlineAnalyzerParsesStructuredJSONAndUsesHeaderKey() async throws {
        MockClassroomGeminiProtocol.handler = { req in
            XCTAssertEqual(req.value(forHTTPHeaderField: "x-goog-api-key"), "AIzaGeminiTestKey")
            XCTAssertFalse((req.url?.absoluteString ?? "").contains("AIzaGeminiTestKey"), "API key must be in header, not URL")

            let innerJSON = """
            {
              "summary": "Két fontos határidőd van ezen a héten.",
              "workloadLevel": "high",
              "prioritizedTasks": [
                {
                  "title": "Függvények gyakorló",
                  "courseName": "Matematika 11.A",
                  "urgency": "urgent",
                  "estimatedMinutes": 35,
                  "dueLabel": "Holnap",
                  "actionTip": "Kezdd az 1-2. feladattal ma délután."
                }
              ],
              "studyPlanTips": ["Ne hagyd utolsó estére a matek házit."]
            }
            """
            let escaped = innerJSON
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\n", with: "\\n")
            let envelope = #"{"candidates":[{"content":{"parts":[{"text":"```json\n\#(escaped)\n```"}]}}]}"#
            return (200, Data(envelope.utf8))
        }

        let analyzer = GeminiDeadlineAnalyzer(session: makeMockSession())
        let sample = [
            ClassroomAssignment(
                id: "w1",
                courseId: "c1",
                courseName: "Matematika 11.A",
                title: "Függvények gyakorló",
                dueDate: Date().addingTimeInterval(86_400)
            )
        ]

        let analysis = try await analyzer.analyzeDeadlines(
            assignments: sample,
            apiKey: "AIzaGeminiTestKey",
            language: .hungarian,
            now: Date()
        )
        XCTAssertEqual(analysis.workloadLevel, "high")
        XCTAssertEqual(analysis.prioritizedTasks.count, 1)
        XCTAssertEqual(analysis.prioritizedTasks.first?.estimatedMinutes, 35)
        XCTAssertEqual(analysis.studyPlanTips.count, 1)
    }

    func testGeminiDeadlineAnalyzerSkipsThinkingPartsAndHandlesLenientTypes() async throws {
        MockClassroomGeminiProtocol.handler = { _ in
            // Simulates Gemini 2.5 Flash returning a `thought: true` reasoning part first,
            // followed by JSON with string `estimatedMinutes` and omitted optional arrays.
            let answerJSON = #"{"summary":"Nyugodt hét.","workloadLevel":"low","prioritizedTasks":[{"title":"Beadandó","courseName":"Töri","urgency":"later","estimatedMinutes":"45"}]}"#
            let escaped = answerJSON.replacingOccurrences(of: "\"", with: "\\\"")
            let envelope = """
            {
              "candidates": [{
                "content": {
                  "parts": [
                    { "thought": true, "text": "Let me analyze the deadlines step by step..." },
                    { "text": "\(escaped)" }
                  ]
                }
              }]
            }
            """
            return (200, Data(envelope.utf8))
        }

        let analyzer = GeminiDeadlineAnalyzer(session: makeMockSession())
        let analysis = try await analyzer.analyzeDeadlines(
            assignments: [],
            apiKey: "AIzaGeminiTestKey",
            language: .hungarian,
            now: Date()
        )
        XCTAssertEqual(analysis.summary, "Nyugodt hét.")
        XCTAssertEqual(analysis.workloadLevel, "low")
        XCTAssertEqual(analysis.prioritizedTasks.first?.estimatedMinutes, 45)
        XCTAssertTrue(analysis.studyPlanTips.isEmpty)
    }

    @MainActor
    func testClassroomCredentialsStoreAndViewModelDisconnect() {
        let store = ClassroomCredentialsStore(secureStore: ClassroomMemorySecureStore())
        store.save(ClassroomIntegrationKeys(classroomCredential: "ya29.abc", geminiApiKey: "AIza123"))

        let vm = ClassroomViewModel(credentialsStore: store)
        XCTAssertTrue(vm.isConnected)
        XCTAssertTrue(vm.hasGeminiKey)

        vm.disconnect()
        XCTAssertFalse(vm.isConnected)
        XCTAssertFalse(vm.hasGeminiKey)
        XCTAssertFalse(store.load().hasClassroomCredential)
    }

    // MARK: - Google OAuth 2.0 (iOS PKCE S256 + Refresh Token) Tests

    func testClientIDNormalizationValidationAndReversedRedirectURI() {
        let parsed = GoogleClassroomAuthenticator.parseClientID("  1234567890-abcdef123.apps.googleusercontent.com  ")
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.normalizedClientId, "1234567890-abcdef123.apps.googleusercontent.com")
        XCTAssertEqual(parsed?.prefix, "1234567890-abcdef123")
        XCTAssertEqual(parsed?.callbackURLScheme, "com.googleusercontent.apps.1234567890-abcdef123")
        XCTAssertEqual(parsed?.redirectURI, "com.googleusercontent.apps.1234567890-abcdef123:/oauth2redirect/google")

        // Reject invalid client IDs
        XCTAssertNil(GoogleClassroomAuthenticator.parseClientID(""))
        XCTAssertNil(GoogleClassroomAuthenticator.parseClientID(".apps.googleusercontent.com"))
        XCTAssertNil(GoogleClassroomAuthenticator.parseClientID("12345-not-google.com"))
        XCTAssertNil(GoogleClassroomAuthenticator.parseClientID("bad space.apps.googleusercontent.com"))
    }

    func testPKCES256ChallengeAndAuthorizationURLParameters() {
        // RFC 7636 Appendix B known test vector
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        let challenge = GoogleClassroomAuthenticator.codeChallenge(for: verifier)
        XCTAssertEqual(challenge, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")

        let parsed = GoogleClassroomAuthenticator.parseClientID("999-test.apps.googleusercontent.com")!
        let url = GoogleClassroomAuthenticator.buildAuthorizationURL(
            parsedClient: parsed,
            codeChallenge: challenge,
            state: "state_abc123"
        )!
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func q(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }

        XCTAssertEqual(url.host, "accounts.google.com")
        XCTAssertEqual(q("client_id"), "999-test.apps.googleusercontent.com")
        XCTAssertEqual(q("redirect_uri"), "com.googleusercontent.apps.999-test:/oauth2redirect/google")
        XCTAssertEqual(q("response_type"), "code")
        XCTAssertEqual(q("code_challenge"), challenge)
        XCTAssertEqual(q("code_challenge_method"), "S256")
        XCTAssertEqual(q("state"), "state_abc123")
        XCTAssertEqual(q("access_type"), "offline")
        XCTAssertEqual(q("prompt"), "consent")
        XCTAssertTrue((q("scope") ?? "").contains("classroom.courses.readonly"))
        XCTAssertTrue((q("scope") ?? "").contains("classroom.coursework.me.readonly"))
    }

    func testCallbackURLValidationAndErrorMapping() throws {
        let validURL = URL(string: "com.googleusercontent.apps.999-test:/oauth2redirect/google?code=auth_code_1&state=st1")!
        XCTAssertEqual(try GoogleClassroomAuthenticator.parseCallbackURL(validURL, expectedState: "st1"), "auth_code_1")

        XCTAssertThrowsError(try GoogleClassroomAuthenticator.parseCallbackURL(validURL, expectedState: "wrong_state")) { err in
            XCTAssertEqual(err as? GoogleOAuthError, .stateMismatch)
        }

        let adminBlockedURL = URL(string: "com.googleusercontent.apps.999-test:/oauth2redirect/google?error=admin_policy_enforced")!
        XCTAssertThrowsError(try GoogleClassroomAuthenticator.parseCallbackURL(adminBlockedURL, expectedState: "st1")) { err in
            XCTAssertEqual(err as? GoogleOAuthError, .adminPolicyEnforced)
        }

        let deniedURL = URL(string: "com.googleusercontent.apps.999-test:/oauth2redirect/google?error=access_denied")!
        XCTAssertThrowsError(try GoogleClassroomAuthenticator.parseCallbackURL(deniedURL, expectedState: "st1")) { err in
            XCTAssertEqual(err as? GoogleOAuthError, .accessDenied)
        }
    }

    func testTokenExchangeRefreshAndInvalidGrantHandling() async throws {
        let fixedNow = Date(timeIntervalSince1970: 1_765_000_000)

        // 1. Exchange code -> tokens
        MockClassroomGeminiProtocol.handler = { req in
            XCTAssertEqual(req.url?.absoluteString, "https://oauth2.googleapis.com/token")
            let json = #"{"access_token":"ya29.new_access","expires_in":3600,"refresh_token":"1//new_refresh","token_type":"Bearer"}"#
            return (200, Data(json.utf8))
        }
        let auth = GoogleClassroomAuthenticator(session: makeMockSession())
        let exchanged = try await auth.exchangeCodeForTokens(
            code: "code123",
            codeVerifier: "verifier123",
            clientId: "999-test.apps.googleusercontent.com",
            redirectURI: "com.googleusercontent.apps.999-test:/oauth2redirect/google",
            now: fixedNow
        )
        XCTAssertEqual(exchanged.accessToken, "ya29.new_access")
        XCTAssertEqual(exchanged.refreshToken, "1//new_refresh")
        XCTAssertEqual(exchanged.expiresAt, fixedNow.addingTimeInterval(3600))

        // 2. Refresh token -> rotated access token
        MockClassroomGeminiProtocol.handler = { _ in
            let json = #"{"access_token":"ya29.refreshed_access","expires_in":3599,"token_type":"Bearer"}"#
            return (200, Data(json.utf8))
        }
        let refreshed = try await auth.refreshAccessToken(
            clientId: "999-test.apps.googleusercontent.com",
            refreshToken: "1//new_refresh",
            now: fixedNow
        )
        XCTAssertEqual(refreshed.accessToken, "ya29.refreshed_access")
        XCTAssertNil(refreshed.refreshToken)

        // 3. invalid_grant -> .refreshTokenExpired
        MockClassroomGeminiProtocol.handler = { _ in
            let json = #"{"error":"invalid_grant","error_description":"Token has been expired or revoked."}"#
            return (400, Data(json.utf8))
        }
        do {
            _ = try await auth.refreshAccessToken(
                clientId: "999-test.apps.googleusercontent.com",
                refreshToken: "1//expired_refresh",
                now: fixedNow
            )
            XCTFail("Expected refreshTokenExpired error")
        } catch let err as GoogleOAuthError {
            XCTAssertEqual(err, .refreshTokenExpired)
        }
    }

    func testBackwardCompatibleIntegrationKeysDecoding() throws {
        // Legacy Keychain payload before OAuth fields existed
        let legacyJSON = #"{"classroomCredential":"ya29.legacy","geminiApiKey":"AIzaLegacy"}"#
        let decoded = try JSONDecoder().decode(ClassroomIntegrationKeys.self, from: Data(legacyJSON.utf8))
        XCTAssertEqual(decoded.classroomCredential, "ya29.legacy")
        XCTAssertEqual(decoded.geminiApiKey, "AIzaLegacy")
        XCTAssertEqual(decoded.googleClientId, "")
        XCTAssertEqual(decoded.refreshToken, "")
        XCTAssertNil(decoded.accessTokenExpiresAt)
        XCTAssertTrue(decoded.isClassroomConnected)
        XCTAssertFalse(decoded.hasOAuthRefreshToken)
    }

    @MainActor
    func testAutoRefreshOnExpiredTokenAndSingleRetryOn401() async {
        actor StubClassroomClient: GoogleClassroomFetching {
            var failFirstCallWith401: Bool
            var receivedTokens: [String] = []

            init(failFirstCallWith401: Bool) {
                self.failFirstCallWith401 = failFirstCallWith401
            }

            func fetchCoursesAndAssignments(credential: String) async throws -> (courses: [ClassroomCourse], assignments: [ClassroomAssignment]) {
                receivedTokens.append(credential)
                if failFirstCallWith401 && receivedTokens.count == 1 {
                    throw GoogleClassroomError.unauthorized
                }
                return (
                    [ClassroomCourse(id: "c1", name: "Fizika")],
                    [ClassroomAssignment(id: "a1", courseId: "c1", courseName: "Fizika", title: "1. feladat")]
                )
            }
        }

        actor StubOAuthAuthenticator: GoogleClassroomAuthenticating {
            var refreshCallCount = 0

            func signIn(clientId: String) async throws -> GoogleOAuthTokens {
                GoogleOAuthTokens(accessToken: "ya29.initial", refreshToken: "1//ref", expiresAt: Date().addingTimeInterval(3600))
            }

            func refreshAccessToken(clientId: String, refreshToken: String) async throws -> GoogleOAuthTokens {
                refreshCallCount += 1
                return GoogleOAuthTokens(
                    accessToken: "ya29.refreshed_\(refreshCallCount)",
                    refreshToken: nil,
                    expiresAt: Date().addingTimeInterval(3600)
                )
            }
        }

        // Case A: Proactive refresh when access token is within 60s of expiry
        let storeA = ClassroomCredentialsStore(secureStore: ClassroomMemorySecureStore())
        let now = Date()
        storeA.save(ClassroomIntegrationKeys(
            classroomCredential: "ya29.almost_expired",
            geminiApiKey: "",
            googleClientId: "123-ios.apps.googleusercontent.com",
            refreshToken: "1//valid_refresh",
            accessTokenExpiresAt: now.addingTimeInterval(30) // <= 60s buffer -> expired!
        ))
        let clientA = StubClassroomClient(failFirstCallWith401: false)
        let authA = StubOAuthAuthenticator()
        let vmA = ClassroomViewModel(credentialsStore: storeA, classroomClient: clientA, authenticator: authA)

        await vmA.syncClassroom(now: now)
        let refreshesA = await authA.refreshCallCount
        let tokensA = await clientA.receivedTokens
        XCTAssertEqual(refreshesA, 1)
        XCTAssertEqual(tokensA, ["ya29.refreshed_1"])
        XCTAssertEqual(vmA.assignments.count, 1)
        XCTAssertEqual(storeA.load().classroomCredential, "ya29.refreshed_1")

        // Case B: Unexpired token gets HTTP 401 -> single silent refresh + retry succeeds
        let storeB = ClassroomCredentialsStore(secureStore: ClassroomMemorySecureStore())
        storeB.save(ClassroomIntegrationKeys(
            classroomCredential: "ya29.revoked_early",
            geminiApiKey: "",
            googleClientId: "123-ios.apps.googleusercontent.com",
            refreshToken: "1//valid_refresh",
            accessTokenExpiresAt: now.addingTimeInterval(1800)
        ))
        let clientB = StubClassroomClient(failFirstCallWith401: true)
        let authB = StubOAuthAuthenticator()
        let vmB = ClassroomViewModel(credentialsStore: storeB, classroomClient: clientB, authenticator: authB)

        await vmB.syncClassroom(now: now)
        let refreshesB = await authB.refreshCallCount
        let tokensB = await clientB.receivedTokens
        XCTAssertEqual(refreshesB, 1)
        XCTAssertEqual(tokensB, ["ya29.revoked_early", "ya29.refreshed_1"])
        XCTAssertNil(vmB.classroomError)
        XCTAssertEqual(vmB.assignments.count, 1)
    }
}
