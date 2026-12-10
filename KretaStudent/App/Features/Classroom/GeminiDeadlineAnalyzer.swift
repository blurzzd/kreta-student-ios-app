import Foundation

public enum GeminiAnalyzerError: Error, Equatable, Sendable {
    case missingApiKey
    case invalidApiKey
    case rateLimited
    case cancelled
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
    private static let defaultModels: [String] = [
        "gemini-3.8-flash",
        "gemini-2.5-flash"
    ]

    private static func endpointURL(for model: String) -> URL {
        let clean = model.hasPrefix("models/") ? String(model.dropFirst(7)) : model
        return URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(clean):generateContent")!
    }

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 90
            config.timeoutIntervalForResource = 120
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
        var candidateModels = Self.defaultModels
        var triedDynamicDiscovery = false
        var idx = 0

        while idx < candidateModels.count {
            let modelName = candidateModels[idx]
            idx += 1

            let generationConfig: [String: Any] = [
                "temperature": 0.2,
                "maxOutputTokens": 2048,
                "responseMimeType": "application/json",
                "responseSchema": responseSchema
            ]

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

            var request = URLRequest(url: Self.endpointURL(for: modelName))
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
            request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

            let data: Data
            let response: URLResponse
            do {
                (data, response) = try await session.data(for: request)
            } catch is CancellationError {
                throw GeminiAnalyzerError.cancelled
            } catch let urlErr as URLError where urlErr.code == .cancelled {
                throw GeminiAnalyzerError.cancelled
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

            if !(200...299).contains(http.statusCode) {
                let apiMsg = Self.extractAPIErrorMessage(from: data)
                if http.statusCode == 400 && (apiMsg?.lowercased().contains("api key") == true || apiMsg?.lowercased().contains("api_key") == true) {
                    throw GeminiAnalyzerError.invalidApiKey
                }
                lastError = apiMsg.map { .serverError($0) } ?? .serverError("HTTP \(http.statusCode)")

                // If hardcoded models returned 404/503, try discovering an active flash model once
                if idx >= candidateModels.count && !triedDynamicDiscovery && (http.statusCode == 404 || http.statusCode == 503) {
                    triedDynamicDiscovery = true
                    if let discovered = await discoverAvailableFlashModel(apiKey: trimmedKey),
                       !candidateModels.contains(discovered) {
                        candidateModels.append(discovered)
                    }
                }
                continue
            }

            return try Self.decodeAnalysisResponse(from: data, now: now)
        }

        throw lastError
    }

    private func discoverAvailableFlashModel(apiKey: String) async -> String? {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse,
              (200...299).contains(http.statusCode),
              let list = try? JSONDecoder().decode(ModelListResponse.self, from: data) else {
            return nil
        }
        let flashModels = (list.models ?? []).filter { m in
            let name = m.name.lowercased()
            let supportsGen = m.supportedGenerationMethods?.contains("generateContent") ?? false
            return supportsGen && name.contains("gemini") && name.contains("flash") && !name.contains("lite")
        }
        // Pick the highest versioned flash model name
        return flashModels.map(\.name).sorted(by: >).first
    }

    private struct ModelListResponse: Decodable {
        let models: [ModelItem]?
        struct ModelItem: Decodable {
            let name: String
            let supportedGenerationMethods: [String]?
        }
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
