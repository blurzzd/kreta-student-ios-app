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
    public var classroomCredential: String
    public var geminiApiKey: String

    public init(classroomCredential: String = "", geminiApiKey: String = "") {
        self.classroomCredential = classroomCredential
        self.geminiApiKey = geminiApiKey
    }

    public var hasClassroomCredential: Bool {
        !classroomCredential.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasGeminiApiKey: Bool {
        !geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public final class ClassroomCredentialsStore: @unchecked Sendable {
    private static let storageKey = "extrafeatures_classroom_gemini_keys_v1"
    private let secureStore: SecureStore

    public init(secureStore: SecureStore = KeychainStore(service: "hu.kretastudent.integrations")) {
        self.secureStore = secureStore
    }

    public func load() -> ClassroomIntegrationKeys {
        guard let data = secureStore.load(forKey: Self.storageKey),
              let decoded = try? JSONDecoder().decode(ClassroomIntegrationKeys.self, from: data) else {
            return ClassroomIntegrationKeys()
        }
        return decoded
    }

    public func save(_ keys: ClassroomIntegrationKeys) {
        let cleaned = ClassroomIntegrationKeys(
            classroomCredential: keys.classroomCredential.trimmingCharacters(in: .whitespacesAndNewlines),
            geminiApiKey: keys.geminiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        if let data = try? JSONEncoder().encode(cleaned) {
            try? secureStore.save(data, forKey: Self.storageKey)
        }
    }

    public func clear() {
        secureStore.delete(forKey: Self.storageKey)
    }
}
