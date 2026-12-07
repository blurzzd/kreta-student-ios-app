import Foundation

/// A purely local, non-persisted hypothetical grade used in the What-If Average Calculator.
public struct SimulatedGrade: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let grade: Int
    public let weightPercent: Int

    public init(id: UUID = UUID(), grade: Int, weightPercent: Int = 100) {
        self.id = id
        self.grade = GradeCalculator.clampGrade(grade)
        self.weightPercent = GradeCalculator.clampWeight(weightPercent)
    }
}

/// Mathematically sound weighted grade average, What-If simulation, and chronological trend calculations.
/// Never fabricates averages when no numeric grades exist.
public enum GradeCalculator {
    public static let minGrade = 1
    public static let maxGrade = 5
    public static let minWeightPercent = 1
    public static let maxWeightPercent = 999

    public static func clampGrade(_ grade: Int) -> Int {
        min(max(grade, minGrade), maxGrade)
    }

    public static func clampWeight(_ weight: Int) -> Int {
        min(max(weight, minWeightPercent), maxWeightPercent)
    }

    /// Extracts numeric grade (1...5) from KRÉTA evaluation display strings like `"Jeles(5)"`, `"Jó(4)"`, or `"5"`.
    public static func numericValue(from text: String?) -> Double? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        // Match "(5)" inside "Jeles(5)"
        if let regex = try? NSRegularExpression(pattern: #"\(([1-5])\)"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text),
           let val = Double(text[range]) {
            return val
        }
        if let direct = Double(text), (1.0...5.0).contains(direct) {
            return direct
        }
        return nil
    }

    /// Returns raw weighted sum and total weight across all non-deleted numeric evaluations.
    public static func weightedTotals(for evaluations: [EvaluationItem]) -> (weightedSum: Double, totalWeight: Double) {
        var weightedSum = 0.0
        var totalWeight = 0.0
        for item in evaluations where !item.isDeleted {
            guard let grade = item.numericGrade else { continue }
            let weight = Double(max(item.weightPercent ?? 100, 1))
            weightedSum += grade * weight
            totalWeight += weight
        }
        return (weightedSum, totalWeight)
    }

    /// Computes weighted average using each evaluation's `weightPercent` (`Suly`, defaulting to 100 when valid grade exists).
    /// Returns `nil` if there are zero numeric evaluations.
    public static func weightedAverage(for evaluations: [EvaluationItem]) -> Double? {
        let totals = weightedTotals(for: evaluations)
        guard totals.totalWeight > 0 else { return nil }
        return totals.weightedSum / totals.totalWeight
    }

    /// Computes the projected weighted average when combining real evaluations with hypothetical `SimulatedGrade` entries.
    /// Returns `nil` when neither real evaluations nor simulated grades contribute any numeric weight.
    public static func simulatedWeightedAverage(
        evaluations: [EvaluationItem],
        simulatedGrades: [SimulatedGrade]
    ) -> Double? {
        var totals = weightedTotals(for: evaluations)
        for sim in simulatedGrades {
            let clampedGrade = Double(clampGrade(sim.grade))
            let clampedWeight = Double(clampWeight(sim.weightPercent))
            totals.weightedSum += clampedGrade * clampedWeight
            totals.totalWeight += clampedWeight
        }
        guard totals.totalWeight > 0 else { return nil }
        return totals.weightedSum / totals.totalWeight
    }

    /// Computes overall academic GPA across subjects eligible for academic average.
    /// Returns `nil` when no eligible subject has a verified numeric average.
    public static func overallAverage(for subjects: [SubjectGradeSummary]) -> Double? {
        let eligible = subjects.compactMap { subject -> Double? in
            guard !subject.excludedFromAcademicAverage else { return nil }
            return subject.average
        }
        guard !eligible.isEmpty else { return nil }
        let sum = eligible.reduce(0.0, +)
        return sum / Double(eligible.count)
    }

    /// Computes projected overall GPA if a single subject's average is replaced by a simulated average.
    /// Subjects marked `excludedFromAcademicAverage` never affect the overall GPA.
    public static func projectedOverallAverage(
        for subjects: [SubjectGradeSummary],
        replacingSubjectId subjectId: Int,
        withSimulatedAverage simulatedSubjectAverage: Double?
    ) -> Double? {
        guard !subjects.isEmpty else { return nil }
        var values: [Double] = []

        for subject in subjects where !subject.excludedFromAcademicAverage {
            if subject.subjectId == subjectId {
                if let simAvg = simulatedSubjectAverage {
                    values.append(simAvg)
                }
            } else if let avg = subject.average {
                values.append(avg)
            }
        }

        guard !values.isEmpty else { return nil }
        return values.reduce(0.0, +) / Double(values.count)
    }

    /// Computes cumulative weighted average trend points ordered chronologically.
    public static func cumulativeTrend(for evaluations: [EvaluationItem]) -> [GradeTrendPoint] {
        let sorted = evaluations
            .filter { !$0.isDeleted && $0.numericGrade != nil }
            .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }

        var runningSum = 0.0
        var runningWeight = 0.0
        var points: [GradeTrendPoint] = []

        for item in sorted {
            guard let grade = item.numericGrade, let date = item.date else { continue }
            let weight = Double(max(item.weightPercent ?? 100, 1))
            runningSum += grade * weight
            runningWeight += weight
            let avg = runningSum / runningWeight
            points.append(GradeTrendPoint(id: item.id, date: date, value: avg, latestGrade: grade))
        }
        return points
    }

    /// Builds projected chart points continuing sequentially after the last real evaluation date.
    public static func projectedTrendPoints(
        evaluations: [EvaluationItem],
        simulatedGrades: [SimulatedGrade],
        now: Date = Date()
    ) -> [GradeTrendPoint] {
        guard !simulatedGrades.isEmpty else { return [] }
        let realTrend = cumulativeTrend(for: evaluations)
        var running = weightedTotals(for: evaluations)

        var points: [GradeTrendPoint] = []
        if let lastReal = realTrend.last {
            points.append(lastReal)
        }

        let anchor = max(realTrend.last?.date ?? now, now)
        let calendar = Calendar(identifier: .gregorian)
        for (offset, sim) in simulatedGrades.enumerated() {
            let grade = Double(clampGrade(sim.grade))
            let weight = Double(clampWeight(sim.weightPercent))
            running.weightedSum += grade * weight
            running.totalWeight += weight
            let projectedDate = calendar.date(byAdding: .day, value: offset + 1, to: anchor) ?? anchor
            points.append(
                GradeTrendPoint(
                    id: -1000 - offset,
                    date: projectedDate,
                    value: running.weightedSum / running.totalWeight,
                    latestGrade: grade
                )
            )
        }
        return points
    }
}

public struct GradeTrendPoint: Identifiable, Equatable, Sendable {
    public let id: Int
    public let date: Date
    public let value: Double
    public let latestGrade: Double
}
