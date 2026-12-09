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
        if hadCached {
            syncWorkToWidgets()
        }

        do {
            async let hwTask = provider.loadHomework()
            async let examTask = provider.loadAnnouncedExams()
            self.homework = (try await hwTask).sorted { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }
            self.exams = (try await examTask).sorted { ($0.examDate ?? .distantFuture) < ($1.examDate ?? .distantFuture) }
            syncWorkToWidgets()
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

    private func syncWorkToWidgets() {
        let hwItems = homework.prefix(5).map {
            WidgetHomework(id: $0.id, subject: $0.subjectName, text: $0.text, deadline: $0.deadline)
        }
        let examItems = exams.prefix(4).map {
            WidgetExam(id: $0.id, subject: $0.subjectName, title: $0.title ?? $0.modeName ?? $0.subjectName, date: $0.examDate)
        }
        WidgetSnapshotStore.shared.mutate { snap in
            snap.upcomingHomework = hwItems
            snap.upcomingExams = examItems
        }
    }
}
