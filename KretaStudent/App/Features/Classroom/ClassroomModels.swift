import Foundation

// MARK: - Google Classroom Domain Models

public struct ClassroomCourse: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let section: String?
    public let courseState: String?
    public let alternateLink: String?

    public init(
        id: String,
        name: String,
        section: String? = nil,
        courseState: String? = "ACTIVE",
        alternateLink: String? = nil
    ) {
        self.id = id
        self.name = name
        self.section = section
        self.courseState = courseState
        self.alternateLink = alternateLink
    }
}

public struct ClassroomDueDate: Codable, Equatable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }
}

public struct ClassroomDueTime: Codable, Equatable, Sendable {
    public let hours: Int?
    public let minutes: Int?

    public init(hours: Int? = nil, minutes: Int? = nil) {
        self.hours = hours
        self.minutes = minutes
    }
}

public struct ClassroomAssignment: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let courseId: String
    public let courseName: String
    public let title: String
    public let descriptionText: String?
    public let dueDate: Date?
    public let maxPoints: Double?
    public let alternateLink: String?
    public let isTurnedIn: Bool

    public init(
        id: String,
        courseId: String,
        courseName: String,
        title: String,
        descriptionText: String? = nil,
        dueDate: Date? = nil,
        maxPoints: Double? = nil,
        alternateLink: String? = nil,
        isTurnedIn: Bool = false
    ) {
        self.id = id
        self.courseId = courseId
        self.courseName = courseName
        self.title = title
        self.descriptionText = descriptionText
        self.dueDate = dueDate
        self.maxPoints = maxPoints
        self.alternateLink = alternateLink
        self.isTurnedIn = isTurnedIn
    }
}

// MARK: - Gemini AI Deadline Analysis Models

public struct GeminiPrioritizedTask: Codable, Identifiable, Equatable, Sendable {
    public var id: String { "\(courseName)|\(title)" }
    public let title: String
    public let courseName: String
    public let urgency: String // "urgent", "soon", "later"
    public let estimatedMinutes: Int?
    public let dueLabel: String?
    public let actionTip: String

    public init(
        title: String,
        courseName: String,
        urgency: String,
        estimatedMinutes: Int? = nil,
        dueLabel: String? = nil,
        actionTip: String
    ) {
        self.title = title
        self.courseName = courseName
        self.urgency = urgency
        self.estimatedMinutes = estimatedMinutes
        self.dueLabel = dueLabel
        self.actionTip = actionTip
    }

    private enum CodingKeys: String, CodingKey {
        case title
        case courseName
        case urgency
        case estimatedMinutes
        case dueLabel
        case actionTip
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? "—"
        self.courseName = try c.decodeIfPresent(String.self, forKey: .courseName) ?? ""
        self.urgency = (try c.decodeIfPresent(String.self, forKey: .urgency) ?? "soon").lowercased()
        if let intVal = try? c.decodeIfPresent(Int.self, forKey: .estimatedMinutes) {
            self.estimatedMinutes = intVal
        } else if let dblVal = try? c.decodeIfPresent(Double.self, forKey: .estimatedMinutes) {
            self.estimatedMinutes = Int(dblVal.rounded())
        } else if let strVal = try? c.decodeIfPresent(String.self, forKey: .estimatedMinutes),
                  let parsed = Int(strVal.filter(\.isNumber)) {
            self.estimatedMinutes = parsed
        } else {
            self.estimatedMinutes = nil
        }
        self.dueLabel = try c.decodeIfPresent(String.self, forKey: .dueLabel)
        self.actionTip = try c.decodeIfPresent(String.self, forKey: .actionTip) ?? ""
    }
}

public struct ClassroomDeadlineAnalysis: Codable, Equatable, Sendable {
    public let summary: String
    public let workloadLevel: String // "low", "moderate", "high", "critical"
    public let prioritizedTasks: [GeminiPrioritizedTask]
    public let studyPlanTips: [String]
    public let generatedAt: Date

    public init(
        summary: String,
        workloadLevel: String,
        prioritizedTasks: [GeminiPrioritizedTask],
        studyPlanTips: [String],
        generatedAt: Date = Date()
    ) {
        self.summary = summary
        self.workloadLevel = workloadLevel
        self.prioritizedTasks = prioritizedTasks
        self.studyPlanTips = studyPlanTips
        self.generatedAt = generatedAt
    }
}

// MARK: - Keychain Integration Credentials Store

public struct ClassroomIntegrationKeys: Codable, Equatable, Sendable {
    /// Current Google Classroom OAuth 2.0 access token (or legacy manually pasted token).
    public var classroomCredential: String
    public var geminiApiKey: String
    /// User-supplied Google Cloud iOS OAuth Client ID (`<prefix>.apps.googleusercontent.com`).
    public var googleClientId: String
    /// Long-lived OAuth 2.0 refresh token issued by Google (`access_type=offline`).
    public var refreshToken: String
    /// Expiration timestamp of `classroomCredential` when obtained via OAuth 2.0.
    public var accessTokenExpiresAt: Date?

    public init(
        classroomCredential: String = "",
        geminiApiKey: String = "",
        googleClientId: String = "",
        refreshToken: String = "",
        accessTokenExpiresAt: Date? = nil
    ) {
        self.classroomCredential = classroomCredential
        self.geminiApiKey = geminiApiKey
        self.googleClientId = googleClientId
        self.refreshToken = refreshToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
    }

    private enum CodingKeys: String, CodingKey {
        case classroomCredential
        case geminiApiKey
        case googleClientId
        case refreshToken
        case accessTokenExpiresAt
    }

    /// Backward-compatible decoder: older Keychain entries without OAuth fields decode cleanly.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.classroomCredential = try container.decodeIfPresent(String.self, forKey: .classroomCredential) ?? ""
        self.geminiApiKey = try container.decodeIfPresent(String.self, forKey: .geminiApiKey) ?? ""
        self.googleClientId = try container.decodeIfPresent(String.self, forKey: .googleClientId) ?? ""
        self.refreshToken = try container.decodeIfPresent(String.self, forKey: .refreshToken) ?? ""
        self.accessTokenExpiresAt = try container.decodeIfPresent(Date.self, forKey: .accessTokenExpiresAt)
    }

    public var hasClassroomCredential: Bool {
        !classroomCredential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasGeminiApiKey: Bool {
        !geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasValidClientId: Bool {
        GoogleClassroomAuthenticator.parseClientID(googleClientId) != nil
    }

    public var hasOAuthRefreshToken: Bool {
        !refreshToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var isAccessTokenExpired: Bool {
        isAccessTokenExpired(at: Date())
    }

    /// Treats tokens within 60 seconds of expiry (or missing) as expired so refresh happens proactively.
    public func isAccessTokenExpired(at now: Date) -> Bool {
        guard hasClassroomCredential else { return true }
        guard let expiresAt = accessTokenExpiresAt else { return false }
        return expiresAt.timeIntervalSince(now) <= 60
    }

    public var isClassroomConnected: Bool {
        hasClassroomCredential || (hasOAuthRefreshToken && hasValidClientId)
    }
}

public final class ClassroomCredentialsStore: @unchecked Sendable {
    private static let storageKey = "extrafeatures_classroom_gemini_keys_v1"
    private let secureStore: SecureStore
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(secureStore: SecureStore = KeychainStore(service: "hu.kretastudent.integrations")) {
        self.secureStore = secureStore
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    public func load() -> ClassroomIntegrationKeys {
        guard let data = secureStore.load(forKey: Self.storageKey) else {
            return ClassroomIntegrationKeys()
        }
        if let decoded = try? decoder.decode(ClassroomIntegrationKeys.self, from: data) {
            return decoded
        }
        // Fallback for legacy Keychain entries encoded with default Date strategy
        if let legacy = try? JSONDecoder().decode(ClassroomIntegrationKeys.self, from: data) {
            return legacy
        }
        return ClassroomIntegrationKeys()
    }

    public func save(_ keys: ClassroomIntegrationKeys) {
        let cleaned = ClassroomIntegrationKeys(
            classroomCredential: keys.classroomCredential.trimmingCharacters(in: .whitespacesAndNewlines),
            geminiApiKey: keys.geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines),
            googleClientId: keys.googleClientId.trimmingCharacters(in: .whitespacesAndNewlines),
            refreshToken: keys.refreshToken.trimmingCharacters(in: .whitespacesAndNewlines),
            accessTokenExpiresAt: keys.accessTokenExpiresAt
        )
        if let data = try? encoder.encode(cleaned) {
            try? secureStore.save(data, forKey: Self.storageKey)
        }
    }

    public func clear() {
        secureStore.delete(forKey: Self.storageKey)
    }
}
