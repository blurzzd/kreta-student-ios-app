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
}
