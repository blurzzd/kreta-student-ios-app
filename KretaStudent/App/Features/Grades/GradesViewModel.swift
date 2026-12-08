import Combine
import Foundation

@MainActor
public final class GradesViewModel: ObservableObject {
    @Published public private(set) var subjects: [SubjectGradeSummary] = []
    @Published public private(set) var evaluationsBySubject: [Int: [EvaluationItem]] = [:]
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public init() {}

    public var overallAverage: Double? {
        GradeCalculator.overallAverage(for: subjects)
    }

    public var allEvaluations: [EvaluationItem] {
        evaluationsBySubject.values
            .flatMap { $0 }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    public var overallTrend: [GradeTrendPoint] {
        GradeCalculator.cumulativeTrend(for: allEvaluations)
    }

    public func load(using provider: KretaDataProvider) async {
        isLoading = true
        error = nil
        defer { isLoading = false }

        if let cachedSummaries = await provider.cachedSubjectSummaries() {
            self.subjects = cachedSummaries.sorted {
                $0.subjectName.localizedCaseInsensitiveCompare($1.subjectName) == .orderedAscending
            }
            var cachedMap: [Int: [EvaluationItem]] = [:]
            for subject in cachedSummaries {
                if let evals = await provider.cachedSubjectEvaluations(subjectId: subject.subjectId, subjectName: subject.subjectName) {
                    cachedMap[subject.subjectId] = evals
                }
            }
            if !cachedMap.isEmpty {
                self.evaluationsBySubject = cachedMap
            }
        }

        do {
            let summaries = try await provider.loadSubjectSummaries()
            self.subjects = summaries.sorted {
                $0.subjectName.localizedCaseInsensitiveCompare($1.subjectName) == .orderedAscending
            }

            var map: [Int: [EvaluationItem]] = [:]
            for subject in summaries {
                if let details = try? await provider.loadSubjectEvaluations(subjectId: subject.subjectId, subjectName: subject.subjectName) {
                    map[subject.subjectId] = details
                } else if let existing = evaluationsBySubject[subject.subjectId] {
                    map[subject.subjectId] = existing
                }
            }
            self.evaluationsBySubject = map
        } catch let kErr as KretaError {
            if kErr != .cancelled && self.subjects.isEmpty {
                self.error = kErr
            }
        } catch {
            if self.subjects.isEmpty {
                self.error = .networkFailure(error.localizedDescription)
            }
        }
    }

    public func evaluations(for subject: SubjectGradeSummary) -> [EvaluationItem] {
        evaluationsBySubject[subject.subjectId] ?? []
    }
}
