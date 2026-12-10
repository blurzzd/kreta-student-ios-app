import Foundation

public enum GoogleClassroomError: Error, Equatable, Sendable {
    case missingCredential
    case oauthTokenRequired
    case unauthorized
    case networkFailure(String)
    case serverError(Int, String)
    case decodingFailure
}

public protocol GoogleClassroomFetching: Sendable {
    func fetchCoursesAndAssignments(credential: String) async throws -> (courses: [ClassroomCourse], assignments: [ClassroomAssignment])
}

/// Real Google Classroom REST API v1 client (`https://classroom.googleapis.com/v1/`).
/// Supports OAuth 2.0 Bearer access tokens (recommended for private student courses) and also
/// gracefully handles raw API keys by reporting a clear OAuth guidance error if Google rejects them.
public final class GoogleClassroomClient: GoogleClassroomFetching, @unchecked Sendable {
    private let session: URLSession
    private let baseURL = "https://classroom.googleapis.com/v1"

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 45
            self.session = URLSession(configuration: config)
        }
    }

    public func fetchCoursesAndAssignments(
        credential: String
    ) async throws -> (courses: [ClassroomCourse], assignments: [ClassroomAssignment]) {
        let trimmed = Self.normalizeCredential(credential)
        guard !trimmed.isEmpty else {
            throw GoogleClassroomError.missingCredential
        }

        let coursesResp: CoursesResponse = try await get(
            path: "/courses",
            queryItems: [
                URLQueryItem(name: "courseStates", value: "ACTIVE"),
                URLQueryItem(name: "pageSize", value: "30")
            ],
            credential: trimmed
        )

        let courses = (coursesResp.courses ?? []).map {
            ClassroomCourse(
                id: $0.id,
                name: $0.name,
                section: $0.section,
                courseState: $0.courseState,
                alternateLink: $0.alternateLink
            )
        }

        guard !courses.isEmpty else {
            return ([], [])
        }

        // Fetch courseWork and studentSubmissions concurrently across courses (bounded concurrency = 4)
        let maxConcurrency = 4
        var allAssignments: [ClassroomAssignment] = []

        await withTaskGroup(of: [ClassroomAssignment].self) { group in
            var iterator = courses.makeIterator()
            for _ in 0..<min(maxConcurrency, courses.count) {
                if let course = iterator.next() {
                    group.addTask {
                        await self.fetchAssignmentsForCourse(course, credential: trimmed)
                    }
                }
            }
            while let courseAssignments = await group.next() {
                allAssignments.append(contentsOf: courseAssignments)
                if let nextCourse = iterator.next() {
                    group.addTask {
                        await self.fetchAssignmentsForCourse(nextCourse, credential: trimmed)
                    }
                }
            }
        }

        let sorted = allAssignments.sorted { lhs, rhs in
            if lhs.isTurnedIn != rhs.isTurnedIn {
                return !lhs.isTurnedIn
            }
            return (lhs.dueDate ?? .distantFuture) < (rhs.dueDate ?? .distantFuture)
        }

        return (courses, sorted)
    }

    private func fetchAssignmentsForCourse(
        _ course: ClassroomCourse,
        credential: String
    ) async -> [ClassroomAssignment] {
        async let workResp: CourseWorkResponse? = try? get(
            path: "/courses/\(course.id)/courseWork",
            queryItems: [
                URLQueryItem(name: "orderBy", value: "dueDate asc"),
                URLQueryItem(name: "pageSize", value: "30")
            ],
            credential: credential
        )
        async let subsResp: StudentSubmissionsResponse? = try? get(
            path: "/courses/\(course.id)/courseWork/-/studentSubmissions",
            queryItems: [
                URLQueryItem(name: "states", value: "TURNED_IN"),
                URLQueryItem(name: "states", value: "RETURNED"),
                URLQueryItem(name: "pageSize", value: "50")
            ],
            credential: credential
        )

        guard let workItems = (await workResp)?.courseWork, !workItems.isEmpty else {
            return []
        }
        let completedIDs = Set((await subsResp)?.studentSubmissions?.map(\.courseWorkId) ?? [])

        return workItems.map { item in
            let resolvedDueDate = Self.buildDate(dueDate: item.dueDate, dueTime: item.dueTime)
            return ClassroomAssignment(
                id: item.id,
                courseId: course.id,
                courseName: course.name,
                title: item.title,
                descriptionText: item.description,
                dueDate: resolvedDueDate,
                maxPoints: item.maxPoints,
                alternateLink: item.alternateLink,
                isTurnedIn: completedIDs.contains(item.id)
            )
        }
    }

    private func get<T: Decodable>(
        path: String,
        queryItems: [URLQueryItem],
        credential: String
    ) async throws -> T {
        guard var components = URLComponents(string: "\(baseURL)\(path)") else {
            throw GoogleClassroomError.networkFailure("Invalid Classroom URL")
        }

        let looksLikePublicAPIKey = credential.hasPrefix("AIza")
        var items = queryItems
        if looksLikePublicAPIKey {
            items.append(URLQueryItem(name: "key", value: credential))
        }
        components.queryItems = items

        guard let url = components.url else {
            throw GoogleClassroomError.networkFailure("Invalid Classroom URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if !looksLikePublicAPIKey {
            request.setValue("Bearer \(credential)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GoogleClassroomError.networkFailure(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw GoogleClassroomError.networkFailure("Non-HTTP response")
        }

        if http.statusCode == 401 {
            throw looksLikePublicAPIKey ? GoogleClassroomError.oauthTokenRequired : GoogleClassroomError.unauthorized
        }
        if http.statusCode == 403 {
            throw looksLikePublicAPIKey ? GoogleClassroomError.oauthTokenRequired : GoogleClassroomError.serverError(403, "Insufficient Classroom scopes")
        }
        guard (200...299).contains(http.statusCode) else {
            throw GoogleClassroomError.serverError(http.statusCode, "HTTP \(http.statusCode)")
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw GoogleClassroomError.decodingFailure
        }
    }

    static func normalizeCredential(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("bearer ") {
            return String(trimmed.dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    static func buildDate(dueDate: ClassroomDueDate?, dueTime: ClassroomDueTime?) -> Date? {
        guard let dueDate else { return nil }
        var comps = DateComponents()
        comps.calendar = Calendar(identifier: .gregorian)
        // Google Classroom API returns dueTime in UTC; if omitted, default to end of day in Budapest time
        if let dueTime, dueTime.hours != nil || dueTime.minutes != nil {
            comps.timeZone = TimeZone(secondsFromGMT: 0)
            comps.year = dueDate.year
            comps.month = dueDate.month
            comps.day = dueDate.day
            comps.hour = dueTime.hours ?? 23
            comps.minute = dueTime.minutes ?? 59
        } else {
            comps.timeZone = KretaDateParser.budapestTimeZone
            comps.year = dueDate.year
            comps.month = dueDate.month
            comps.day = dueDate.day
            comps.hour = 23
            comps.minute = 59
        }
        return comps.date
    }

    // MARK: - Raw API DTOs

    private struct CoursesResponse: Decodable {
        let courses: [RawCourse]?
    }

    private struct RawCourse: Decodable {
        let id: String
        let name: String
        let section: String?
        let courseState: String?
        let alternateLink: String?
    }

    private struct CourseWorkResponse: Decodable {
        let courseWork: [RawCourseWork]?
    }

    private struct RawCourseWork: Decodable {
        let id: String
        let title: String
        let description: String?
        let dueDate: ClassroomDueDate?
        let dueTime: ClassroomDueTime?
        let maxPoints: Double?
        let alternateLink: String?
    }

    private struct StudentSubmissionsResponse: Decodable {
        let studentSubmissions: [RawSubmission]?
    }

    private struct RawSubmission: Decodable {
        let courseWorkId: String
        let state: String?
    }
}
