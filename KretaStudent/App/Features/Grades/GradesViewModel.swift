import Combine
import Foundation

@MainActor
public final class GradesViewModel: ObservableObject {
    @Published public private(set) var subjects: [SubjectGradeSummary] = [] {
        didSet {
            overallAverage = GradeCalculator.overallAverage(for: subjects)
        }
    }
    @Published public private(set) var evaluationsBySubject: [Int: [EvaluationItem]] = [:] {
        didSet {
            rebuildEvaluationAggregates()
        }
    }
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var error: KretaError?

    public private(set) var overallAverage: Double?
    public private(set) var allEvaluations: [EvaluationItem] = []
    public private(set) var overallTrend: [GradeTrendPoint] = []

    public init() {}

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
            syncGradesToWidgets()
        }

        do {
            let summaries = try await provider.loadSubjectSummaries()
            self.subjects = summaries.sorted {
                $0.subjectName.localizedCaseInsensitiveCompare($1.subjectName) == .orderedAscending
            }

            let existingMap = evaluationsBySubject
            let fetchedMap = await fetchEvaluationsConcurrently(for: summaries, using: provider)
            var mergedMap: [Int: [EvaluationItem]] = [:]
            for subject in summaries {
                if let details = fetchedMap[subject.subjectId] {
                    mergedMap[subject.subjectId] = details
                } else if let existing = existingMap[subject.subjectId] {
                    mergedMap[subject.subjectId] = existing
                }
            }
            self.evaluationsBySubject = mergedMap
            syncGradesToWidgets()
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

    private func rebuildEvaluationAggregates() {
        let sorted = evaluationsBySubject.values
            .flatMap { $0 }
            .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
        allEvaluations = sorted
        overallTrend = GradeCalculator.cumulativeTrend(for: sorted)
    }

    private func syncGradesToWidgets() {
        guard overallAverage != nil || !allEvaluations.isEmpty else { return }
        let recent = allEvaluations.prefix(4).map { g in
            WidgetGrade(
                id: g.id,
                subject: g.subjectName ?? "",
                badgeText: g.shortBadgeText,
                numericValue: g.numericGrade,
                weightPercent: g.weightPercent,
                date: g.date
            )
        }
        WidgetSnapshotStore.shared.mutate { snap in
            if let avg = overallAverage {
                snap.overallAverage = avg
            }
            if !recent.isEmpty {
                snap.recentGrades = recent
            }
        }
    }

    private func fetchEvaluationsConcurrently(
        for summaries: [SubjectGradeSummary],
        using provider: KretaDataProvider
    ) async -> [Int: [EvaluationItem]] {
        let maxConcurrency = 4
        var result: [Int: [EvaluationItem]] = [:]
        await withTaskGroup(of: (Int, [EvaluationItem]?).self) { group in
            var iterator = summaries.makeIterator()
            for _ in 0..<min(maxConcurrency, summaries.count) {
                if let subject = iterator.next() {
                    group.addTask {
                        let details = try? await provider.loadSubjectEvaluations(
                            subjectId: subject.subjectId,
                            subjectName: subject.subjectName
                        )
                        return (subject.subjectId, details)
                    }
                }
            }
            while let (subjectId, details) = await group.next() {
                if let details {
                    result[subjectId] = details
                }
                if let nextSubject = iterator.next() {
                    group.addTask {
                        let details = try? await provider.loadSubjectEvaluations(
                            subjectId: nextSubject.subjectId,
                            subjectName: nextSubject.subjectName
                        )
                        return (nextSubject.subjectId, details)
                    }
                }
            }
        }
        return result
    }
}
