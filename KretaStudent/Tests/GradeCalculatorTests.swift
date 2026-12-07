import XCTest
@testable import KretaStudent

final class GradeCalculatorTests: XCTestCase {
    func testNumericExtractionFromHungarianLabels() {
        XCTAssertEqual(GradeCalculator.numericValue(from: "Jeles(5)"), 5.0)
        XCTAssertEqual(GradeCalculator.numericValue(from: "Jó(4)"), 4.0)
        XCTAssertEqual(GradeCalculator.numericValue(from: "Közepes(3)"), 3.0)
        XCTAssertEqual(GradeCalculator.numericValue(from: "Elégséges(2)"), 2.0)
        XCTAssertEqual(GradeCalculator.numericValue(from: "Elégtelen(1)"), 1.0)
        XCTAssertEqual(GradeCalculator.numericValue(from: "5"), 5.0)
        XCTAssertNil(GradeCalculator.numericValue(from: "Szöveges értékelés"))
        XCTAssertNil(GradeCalculator.numericValue(from: nil))
    }

    func testWeightedAverageMathematicallyAccurate() {
        let evals = [
            EvaluationItem(id: 1, dateRaw: "2026-09-15T00:00:00", gradeLabel: "Jeles(5)", weightPercent: 100),
            EvaluationItem(id: 2, dateRaw: "2026-10-15T00:00:00", gradeLabel: "Jó(4)", weightPercent: 200),
            EvaluationItem(id: 3, dateRaw: "2026-11-15T00:00:00", gradeLabel: "Elégtelen(1)", weightPercent: 100, isDeleted: true)
        ]
        // (5*100 + 4*200) / 300 = 1300 / 300 = 4.3333...
        let avg = GradeCalculator.weightedAverage(for: evals)
        XCTAssertNotNil(avg)
        XCTAssertEqual(avg ?? 0, 13.0 / 3.0, accuracy: 0.0001)
    }

    func testEmptyEvaluationsReturnsNilNeverFabricatesAverage() {
        XCTAssertNil(GradeCalculator.weightedAverage(for: []))
        XCTAssertNil(GradeCalculator.overallAverage(for: [
            SubjectGradeSummary(id: 1, subjectId: 10, subjectName: "Magatartás", average: 5.0, excludedFromAcademicAverage: true),
            SubjectGradeSummary(id: 2, subjectId: 11, subjectName: "Fizika", average: nil)
        ]))
    }

    func testOverallAverageExcludesNonAcademicSubjects() {
        let subjects = [
            SubjectGradeSummary(id: 1, subjectId: 10, subjectName: "Matematika", average: 5.0, excludedFromAcademicAverage: false),
            SubjectGradeSummary(id: 2, subjectId: 11, subjectName: "Történelem", average: 4.0, excludedFromAcademicAverage: false),
            SubjectGradeSummary(id: 3, subjectId: 12, subjectName: "Magatartás", average: 2.0, excludedFromAcademicAverage: true)
        ]
        XCTAssertEqual(GradeCalculator.overallAverage(for: subjects) ?? 0, 4.5, accuracy: 0.0001)
    }

    func testCumulativeTrendSortedChronologically() {
        let evals = [
            EvaluationItem(id: 2, dateRaw: "2026-11-01T00:00:00", gradeLabel: "Jó(4)", weightPercent: 100),
            EvaluationItem(id: 1, dateRaw: "2026-09-01T00:00:00", gradeLabel: "Jeles(5)", weightPercent: 100)
        ]
        let trend = GradeCalculator.cumulativeTrend(for: evals)
        XCTAssertEqual(trend.count, 2)
        XCTAssertEqual(trend[0].value, 5.0, accuracy: 0.0001)
        XCTAssertEqual(trend[1].value, 4.5, accuracy: 0.0001)
    }

    func testSimulatedGradeClampsBoundsTo1Through5And1Through999Percent() {
        let low = SimulatedGrade(grade: -2, weightPercent: 0)
        XCTAssertEqual(low.grade, 1)
        XCTAssertEqual(low.weightPercent, 1)

        let high = SimulatedGrade(grade: 9, weightPercent: 2500)
        XCTAssertEqual(high.grade, 5)
        XCTAssertEqual(high.weightPercent, 999)
    }

    func testSimulatedWeightedAverageCombinesRealAndMultipleFakeGrades() {
        let real = [
            EvaluationItem(id: 1, dateRaw: "2026-09-15T00:00:00", gradeLabel: "Jeles(5)", weightPercent: 100),
            EvaluationItem(id: 2, dateRaw: "2026-10-15T00:00:00", gradeLabel: "Jó(4)", weightPercent: 100)
        ]
        // Real weighted sum = 900, weight = 200 -> 4.50
        // Add 1 (200%) + 5 (999%): sum = 900 + 200 + 4995 = 6095, weight = 200 + 200 + 999 = 1399
        let simulated = [
            SimulatedGrade(grade: 1, weightPercent: 200),
            SimulatedGrade(grade: 5, weightPercent: 999)
        ]
        let projected = GradeCalculator.simulatedWeightedAverage(evaluations: real, simulatedGrades: simulated)
        XCTAssertNotNil(projected)
        XCTAssertEqual(projected ?? 0, 6095.0 / 1399.0, accuracy: 0.0001)
    }

    func testSimulatedWeightedAverageWithNoRealGradesYet() {
        XCTAssertNil(GradeCalculator.simulatedWeightedAverage(evaluations: [], simulatedGrades: []))

        let simOnly = [
            SimulatedGrade(grade: 5, weightPercent: 1),
            SimulatedGrade(grade: 3, weightPercent: 999)
        ]
        let avg = GradeCalculator.simulatedWeightedAverage(evaluations: [], simulatedGrades: simOnly)
        XCTAssertEqual(avg ?? 0, (5.0 + 2997.0) / 1000.0, accuracy: 0.0001)
    }

    func testProjectedOverallAverageUpdatesEligibleSubjectAndIgnoresExcluded() {
        let subjects = [
            SubjectGradeSummary(id: 1, subjectId: 10, subjectName: "Matematika", average: 4.0, excludedFromAcademicAverage: false),
            SubjectGradeSummary(id: 2, subjectId: 11, subjectName: "Történelem", average: 5.0, excludedFromAcademicAverage: false),
            SubjectGradeSummary(id: 3, subjectId: 12, subjectName: "Magatartás", average: 5.0, excludedFromAcademicAverage: true)
        ]

        // Replacing Matematika (10) 4.0 -> 3.0 gives (3.0 + 5.0) / 2 = 4.0
        let updated = GradeCalculator.projectedOverallAverage(
            for: subjects,
            replacingSubjectId: 10,
            withSimulatedAverage: 3.0
        )
        XCTAssertEqual(updated ?? 0, 4.0, accuracy: 0.0001)

        // Replacing excluded subject (12) leaves overall GPA at (4.0 + 5.0) / 2 = 4.5
        let unchanged = GradeCalculator.projectedOverallAverage(
            for: subjects,
            replacingSubjectId: 12,
            withSimulatedAverage: 2.0
        )
        XCTAssertEqual(unchanged ?? 0, 4.5, accuracy: 0.0001)
    }

    func testProjectedTrendPointsExtendFromLastRealEvaluation() {
        let real = [
            EvaluationItem(id: 1, dateRaw: "2026-10-01T00:00:00", gradeLabel: "Jeles(5)", weightPercent: 100),
            EvaluationItem(id: 2, dateRaw: "2026-11-01T00:00:00", gradeLabel: "Jó(4)", weightPercent: 100)
        ]
        let sim = [SimulatedGrade(grade: 1, weightPercent: 200)]
        let points = GradeCalculator.projectedTrendPoints(evaluations: real, simulatedGrades: sim)
        XCTAssertEqual(points.count, 2)
        XCTAssertEqual(points[0].value, 4.5, accuracy: 0.0001)
        // (5*100 + 4*100 + 1*200) / 400 = 1100 / 400 = 2.75
        XCTAssertEqual(points[1].value, 2.75, accuracy: 0.0001)
    }
}
