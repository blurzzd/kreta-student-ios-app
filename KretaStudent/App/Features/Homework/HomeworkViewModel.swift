import Combine
import Foundation

public enum HomeworkSegment: String, CaseIterable, Identifiable {
    case assignments
    case exams
    public var id: String { rawValue }
}

@MainActor
public final class HomeworkViewModel: ObservableObject {
    @Published public var selectedSegment: HomeworkSegment = .assignments
    @Published public private(set) var homework: [HomeworkItem] = []
    @Published public private(set) var exams: [AnnouncedExam] = []
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public init() {}

    public func load(using provider: KretaDataProvider) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        var hadCached = false
        if let cachedHW = await provider.cachedHomework() {
            self.homework = cachedHW.sorted { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }
            hadCached = true
        }
        if let cachedExams = await provider.cachedAnnouncedExams() {
            self.exams = cachedExams.sorted { ($0.examDate ?? .distantFuture) < ($1.examDate ?? .distantFuture) }
            hadCached = true
        }

        do {
            async let hwTask = provider.loadHomework()
            async let examTask = provider.loadAnnouncedExams()
            self.homework = (try await hwTask).sorted { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }
            self.exams = (try await examTask).sorted { ($0.examDate ?? .distantFuture) < ($1.examDate ?? .distantFuture) }
        } catch let kErr as KretaError {
            if kErr != .cancelled && !hadCached {
                self.error = kErr
            }
        } catch {
            if !hadCached {
                self.error = .networkFailure(error.localizedDescription)
            }
        }
    }
}
