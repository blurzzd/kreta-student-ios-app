import Foundation

/// Mathematically sound weighted grade average and chronological trend calculations.
/// Never fabricates averages when no numeric grades exist.
public enum GradeCalculator {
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

    /// Computes weighted average using each evaluation's `weightPercent` (`Suly`, defaulting to 100 when valid grade exists).
    /// Returns `nil` if there are zero numeric evaluations.
    public static func weightedAverage(for evaluations: [EvaluationItem]) -> Double? {
        var weightedSum = 0.0
        var totalWeight = 0.0
        for item in evaluations where !item.isDeleted {
            guard let grade = item.numericGrade else { continue }
            let weight = Double(max(item.weightPercent ?? 100, 1))
            weightedSum += grade * weight
            totalWeight += weight
        }
        guard totalWeight > 0 else { return nil }
        return weightedSum / totalWeight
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
}

public struct GradeTrendPoint: Identifiable, Equatable, Sendable {
    public let id: Int
    public let date: Date
    public let value: Double
    public let latestGrade: Double
}
