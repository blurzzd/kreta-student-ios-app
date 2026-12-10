import Combine
import Foundation

@MainActor
public final class ClassroomViewModel: ObservableObject {
    @Published public var classroomCredentialInput: String = ""
    @Published public var geminiApiKeyInput: String = ""

    @Published public private(set) var courses: [ClassroomCourse] = []
    @Published public private(set) var assignments: [ClassroomAssignment] = []
    @Published public private(set) var analysis: ClassroomDeadlineAnalysis?
    @Published public private(set) var isConnected: Bool = false
    @Published public private(set) var hasGeminiKey: Bool = false
    @Published public private(set) var isLoadingClassroom: Bool = false
    @Published public private(set) var isAnalyzing: Bool = false
    @Published public private(set) var classroomError: GoogleClassroomError?
    @Published public private(set) var geminiError: GeminiAnalyzerError?
    @Published public var showCompleted: Bool = false

    private let credentialsStore: ClassroomCredentialsStore
    private let classroomClient: any GoogleClassroomFetching
    private let geminiAnalyzer: any GeminiDeadlineAnalyzing

    public init(
        credentialsStore: ClassroomCredentialsStore = ClassroomCredentialsStore(),
        classroomClient: any GoogleClassroomFetching = GoogleClassroomClient(),
        geminiAnalyzer: any GeminiDeadlineAnalyzing = GeminiDeadlineAnalyzer()
    ) {
        self.credentialsStore = credentialsStore
        self.classroomClient = classroomClient
        self.geminiAnalyzer = geminiAnalyzer

        let saved = credentialsStore.load()
        self.classroomCredentialInput = saved.classroomCredential
        self.geminiApiKeyInput = saved.geminiApiKey
        self.isConnected = saved.hasClassroomCredential
        self.hasGeminiKey = saved.hasGeminiApiKey
    }

    public var visibleAssignments: [ClassroomAssignment] {
        showCompleted ? assignments : assignments.filter { !$0.isTurnedIn }
    }

    public var pendingCount: Int {
        assignments.filter { !$0.isTurnedIn }.count
    }

    public func saveKeysAndSync(language: AppLanguage) async {
        let keys = ClassroomIntegrationKeys(
            classroomCredential: classroomCredentialInput,
            geminiApiKey: geminiApiKeyInput
        )
        credentialsStore.save(keys)
        isConnected = keys.hasClassroomCredential
        hasGeminiKey = keys.hasGeminiApiKey

        if keys.hasClassroomCredential {
            await syncClassroom(autoAnalyzeLanguage: keys.hasGeminiApiKey ? language : nil)
        }
    }

    public func syncClassroom(autoAnalyzeLanguage: AppLanguage? = nil) async {
        let saved = credentialsStore.load()
        guard saved.hasClassroomCredential else {
            classroomError = .missingCredential
            return
        }

        isLoadingClassroom = true
        classroomError = nil
        defer { isLoadingClassroom = false }

        do {
            let result = try await classroomClient.fetchCoursesAndAssignments(credential: saved.classroomCredential)
            self.courses = result.courses
            self.assignments = result.assignments
            self.isConnected = true

            if let lang = autoAnalyzeLanguage, saved.hasGeminiApiKey, !result.assignments.isEmpty {
                await analyzeDeadlines(language: lang)
            }
        } catch let err as GoogleClassroomError {
            self.classroomError = err
        } catch {
            self.classroomError = .networkFailure(error.localizedDescription)
        }
    }

    public func analyzeDeadlines(language: AppLanguage) async {
        let saved = credentialsStore.load()
        guard saved.hasGeminiApiKey else {
            geminiError = .missingApiKey
            return
        }

        isAnalyzing = true
        geminiError = nil
        defer { isAnalyzing = false }

        do {
            self.analysis = try await geminiAnalyzer.analyzeDeadlines(
                assignments: assignments,
                apiKey: saved.geminiApiKey,
                language: language,
                now: Date()
            )
        } catch let err as GeminiAnalyzerError {
            self.geminiError = err
        } catch {
            self.geminiError = .networkFailure(error.localizedDescription)
        }
    }

    public func disconnect() {
        credentialsStore.clear()
        classroomCredentialInput = ""
        geminiApiKeyInput = ""
        courses = []
        assignments = []
        analysis = nil
        isConnected = false
        hasGeminiKey = false
        classroomError = nil
        geminiError = nil
    }
}
