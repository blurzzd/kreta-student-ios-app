import Foundation

public enum GeminiAnalyzerError: Error, Equatable, Sendable {
    case missingApiKey
    case invalidApiKey
    case rateLimited
    case serverError(String)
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

/// Real Gemini REST API (`gemini-2.5-flash` with `gemini-2.0-flash` fallback) client that analyzes
/// Google Classroom assignments and deadlines using structured JSON outputs (`responseSchema`),
/// returning a workload summary, prioritized task order, time estimates, and study plan tips
/// in the student's active app language (Hungarian or English).
/// Passes the API key via `x-goog-api-key` header (never in URLs or logs).
public final class GeminiDeadlineAnalyzer: GeminiDeadlineAnalyzing, @unchecked Sendable {
    private let session: URLSession
    private static let modelEndpoints: [URL] = [
        URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent")!,
        URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent")!
    ]

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 35
            config.timeoutIntervalForResource = 65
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
        let responseSchema: [String: Any] = [
            "type": "OBJECT",
            "properties": [
                "summary": ["type": "STRING"],
                "workloadLevel": [
                    "type": "STRING",
                    "enum": ["low", "moderate", "high", "critical"]
                ],
                "prioritizedTasks": [
                    "type": "ARRAY",
                    "items": [
                        "type": "OBJECT",
                        "properties": [
                            "title": ["type": "STRING"],
                            "courseName": ["type": "STRING"],
                            "urgency": [
                                "type": "STRING",
                                "enum": ["urgent", "soon", "later"]
                            ],
                            "estimatedMinutes": ["type": "INTEGER"],
                            "dueLabel": ["type": "STRING"],
                            "actionTip": ["type": "STRING"]
                        ],
                        "required": ["title", "courseName", "urgency", "actionTip"]
                    ]
                ],
                "studyPlanTips": [
                    "type": "ARRAY",
                    "items": ["type": "STRING"]
                ]
            ],
            "required": ["summary", "workloadLevel", "prioritizedTasks", "studyPlanTips"]
        ]

        var lastError: GeminiAnalyzerError = .invalidResponse

        for (index, endpointURL) in Self.modelEndpoints.enumerated() {
            var generationConfig: [String: Any] = [
                "temperature": 0.2,
                "responseMimeType": "application/json",
                "responseSchema": responseSchema
            ]
            // Disable thinking tokens on 2.5-flash so response is fast, clean JSON without thought parts
            if endpointURL.absoluteString.contains("gemini-2.5") {
                generationConfig["thinkingConfig"] = ["thinkingBudget": 0]
            }

            let payload: [String: Any] = [
                "contents": [
                    [
                        "parts": [
                            ["text": prompt]
                        ]
                    ]
                ],
                "generationConfig": generationConfig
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

            if http.statusCode == 401 || http.statusCode == 403 {
                throw GeminiAnalyzerError.invalidApiKey
            }
            if http.statusCode == 429 {
                throw GeminiAnalyzerError.rateLimited
            }

            // If primary model returns 404/503 (unavailable/overloaded) or 400 on thinkingConfig, try fallback model
            if !(200...299).contains(http.statusCode) {
                let apiMsg = Self.extractAPIErrorMessage(from: data)
                if http.statusCode == 400 && (apiMsg?.lowercased().contains("api key") == true || apiMsg?.lowercased().contains("api_key") == true) {
                    throw GeminiAnalyzerError.invalidApiKey
                }
                if index + 1 < Self.modelEndpoints.count && (http.statusCode == 404 || http.statusCode == 503 || http.statusCode == 400) {
                    lastError = apiMsg.map { .serverError($0) } ?? .serverError("HTTP \(http.statusCode)")
                    continue
                }
                if let apiMsg {
                    throw GeminiAnalyzerError.serverError(apiMsg)
                }
                throw GeminiAnalyzerError.serverError("HTTP \(http.statusCode)")
            }

            return try Self.decodeAnalysisResponse(from: data, now: now)
        }

        throw lastError
    }

    static func decodeAnalysisResponse(from data: Data, now: Date) throws -> ClassroomDeadlineAnalysis {
        guard let envelope = try? JSONDecoder().decode(GeminiEnvelope.self, from: data),
              let parts = envelope.candidates?.first?.content?.parts else {
            throw GeminiAnalyzerError.invalidResponse
        }

        // Skip internal reasoning parts (`thought == true`) from Gemini 2.5 models and join actual output text
        let outputParts = parts.filter { $0.thought != true }.compactMap(\.text)
        let rawText = (outputParts.isEmpty ? parts.compactMap(\.text) : outputParts).joined(separator: "\n")
        guard !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GeminiAnalyzerError.invalidResponse
        }

        let cleanedJSON = Self.extractJSONObject(from: Self.stripCodeFences(rawText))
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
        Return ONLY valid JSON matching the required schema:
        - summary: 2-3 sentence overview of upcoming workload and tightest deadlines
        - workloadLevel: one of "low", "moderate", "high", "critical"
        - prioritizedTasks: ordered list with title, courseName, urgency ("urgent"|"soon"|"later"), estimatedMinutes (integer), dueLabel, and a concrete 1-sentence actionTip
        - studyPlanTips: 2 to 4 short actionable scheduling tips (flag any clustered deadlines)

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

    static func extractJSONObject(from text: String) -> String {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            return text
        }
        return String(text[start...end])
    }

    private static func extractAPIErrorMessage(from data: Data) -> String? {
        guard let decoded = try? JSONDecoder().decode(GeminiErrorEnvelope.self, from: data),
              let message = decoded.error?.message,
              !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return message
    }

    private struct GeminiErrorEnvelope: Decodable {
        let error: APIError?
        struct APIError: Decodable {
            let code: Int?
            let message: String?
            let status: String?
        }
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
            let thought: Bool?
        }
    }

    private struct GeminiAnalysisPayload: Decodable {
        let summary: String
        let workloadLevel: String
        let prioritizedTasks: [GeminiPrioritizedTask]
        let studyPlanTips: [String]

        private enum CodingKeys: String, CodingKey {
            case summary
            case workloadLevel
            case prioritizedTasks
            case studyPlanTips
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
            self.workloadLevel = try c.decodeIfPresent(String.self, forKey: .workloadLevel) ?? "moderate"
            self.prioritizedTasks = try c.decodeIfPresent([GeminiPrioritizedTask].self, forKey: .prioritizedTasks) ?? []
            self.studyPlanTips = try c.decodeIfPresent([String].self, forKey: .studyPlanTips) ?? []
        }
    }
}
