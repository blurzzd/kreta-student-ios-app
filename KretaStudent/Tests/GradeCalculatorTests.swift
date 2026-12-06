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
}
