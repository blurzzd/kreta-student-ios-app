import Foundation

public enum GeminiAnalyzerError: Error, Equatable, Sendable {
    case missingApiKey
    case invalidApiKey
    case rateLimited
    case networkFailure(String)
    case invalidResponse
}

public protocol GeminiDeadlineAnalyzing: Sendable {
    func analyzeDeadlines(
        assignments: [ClassroomAssignment],
        apiKey: String,
        language: AppLanguage,
        now: Date
    ) async throws -> ClassroomDeadlineAnalysis
}

/// Real Gemini REST API (`gemini-2.5-flash`) client that analyzes Google Classroom assignments
/// and deadlines, returning a structured workload summary, prioritized task order, time estimates,
/// and study plan tips in the student's active app language (Hungarian or English).
/// Passes the API key via `x-goog-api-key` header (never in URLs or logs).
public final class GeminiDeadlineAnalyzer: GeminiDeadlineAnalyzing, @unchecked Sendable {
    private let session: URLSession
    private let endpointURL = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent")!

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 30
            config.timeoutIntervalForResource = 60
            self.session = URLSession(configuration: config)
        }
    }

    public func analyzeDeadlines(
        assignments: [ClassroomAssignment],
        apiKey: String,
        language: AppLanguage,
        now: Date = Date()
    ) async throws -> ClassroomDeadlineAnalysis {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiAnalyzerError.missingApiKey
        }

        let prompt = Self.buildPrompt(assignments: assignments, language: language, now: now)
        let payload: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        ["text": prompt]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.2,
                "responseMimeType": "application/json"
            ]
        ]

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GeminiAnalyzerError.networkFailure(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw GeminiAnalyzerError.networkFailure("Non-HTTP response")
        }

        if http.statusCode == 400 || http.statusCode == 401 || http.statusCode == 403 {
            throw GeminiAnalyzerError.invalidApiKey
        }
        if http.statusCode == 429 {
            throw GeminiAnalyzerError.rateLimited
        }
        guard (200...299).contains(http.statusCode) else {
            throw GeminiAnalyzerError.invalidResponse
        }

        guard let envelope = try? JSONDecoder().decode(GeminiEnvelope.self, from: data),
              let rawText = envelope.candidates?.first?.content?.parts?.first?.text else {
            throw GeminiAnalyzerError.invalidResponse
        }

        let cleanedJSON = Self.stripCodeFences(rawText)
        guard let jsonData = cleanedJSON.data(using: .utf8),
              let parsed = try? JSONDecoder().decode(GeminiAnalysisPayload.self, from: jsonData) else {
            throw GeminiAnalyzerError.invalidResponse
        }

        return ClassroomDeadlineAnalysis(
            summary: parsed.summary,
            workloadLevel: parsed.workloadLevel.lowercased(),
            prioritizedTasks: parsed.prioritizedTasks,
            studyPlanTips: parsed.studyPlanTips,
            generatedAt: now
        )
    }

    static func buildPrompt(
        assignments: [ClassroomAssignment],
        language: AppLanguage,
        now: Date
    ) -> String {
        let langInstruction = language == .hungarian
            ? "Respond strictly in natural Hungarian (Magyar)."
            : "Respond strictly in concise English."
        let todayStr = KretaDateParser.apiDateString(from: now)

        let pending = assignments.filter { !$0.isTurnedIn }.prefix(20)
        let lines: [String] = pending.map { item in
            let due = item.dueDate.map { KretaDateParser.apiDateString(from: $0) } ?? "No due date"
            let pts = item.maxPoints.map { "\(Int($0)) pts" } ?? "ungraded"
            let snippet = item.descriptionText?
                .replacingOccurrences(of: "\n", with: " ")
                .prefix(140) ?? ""
            return "- Course: \(item.courseName) | Title: \(item.title) | Due: \(due) | Points: \(pts) | Notes: \(snippet)"
        }

        return """
        You are an academic planning assistant for a high school student. Today is \(todayStr).
        \(langInstruction)
        Analyze the following pending Google Classroom assignments and deadlines.
        Return ONLY valid JSON matching this exact schema:
        {
          "summary": "2-3 sentence overview of upcoming workload and tightest deadlines",
          "workloadLevel": "low | moderate | high | critical",
          "prioritizedTasks": [
            {
              "title": "assignment title",
              "courseName": "course name",
              "urgency": "urgent | soon | later",
              "estimatedMinutes": 30,
              "dueLabel": "short human due label",
              "actionTip": "concrete 1-sentence first step"
            }
          ],
          "studyPlanTips": ["2 to 4 short actionable scheduling tips (flag any clustered deadlines)"]
        }

        Assignments:
        \(lines.isEmpty ? "(No pending assignments)" : lines.joined(separator: "\n"))
        """
    }

    static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct GeminiEnvelope: Decodable {
        let candidates: [Candidate]?
        struct Candidate: Decodable {
            let content: Content?
        }
        struct Content: Decodable {
            let parts: [Part]?
        }
        struct Part: Decodable {
            let text: String?
        }
    }

    private struct GeminiAnalysisPayload: Decodable {
        let summary: String
        let workloadLevel: String
        let prioritizedTasks: [GeminiPrioritizedTask]
        let studyPlanTips: [String]
    }
}
