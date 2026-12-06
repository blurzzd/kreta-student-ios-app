import XCTest
@testable import KretaStudent

@MainActor
final class ViewModelTests: XCTestCase {
    func testDashboardAndFeatureViewModelsLoadDemoDataCleanly() async {
        let provider = DemoKretaDataProvider()

        let dashboard = DashboardViewModel()
        await dashboard.load(using: provider)
        XCTAssertNil(dashboard.error)
        XCTAssertNotNil(dashboard.profile)
        XCTAssertNotNil(dashboard.overallAverage)
        XCTAssertFalse(dashboard.recentGrades.isEmpty)

        let timetable = TimetableViewModel()
        await timetable.loadWeek(using: provider)
        XCTAssertNil(timetable.error)
        XCTAssertFalse(timetable.lessons.isEmpty)

        let grades = GradesViewModel()
        await grades.load(using: provider)
        XCTAssertNil(grades.error)
        XCTAssertFalse(grades.subjects.isEmpty)
        XCTAssertFalse(grades.overallTrend.isEmpty)

        let homework = HomeworkViewModel()
        await homework.load(using: provider)
        XCTAssertNil(homework.error)
        XCTAssertFalse(homework.homework.isEmpty)
        XCTAssertFalse(homework.exams.isEmpty)

        let attendance = AttendanceViewModel()
        await attendance.load(using: provider)
        XCTAssertNil(attendance.error)
        XCTAssertEqual(attendance.summary.excusedAbsences, 2)
        XCTAssertEqual(attendance.summary.totalDelayMinutes, 6)

        let announcements = AnnouncementsViewModel()
        await announcements.load(using: provider)
        XCTAssertNil(announcements.error)
        XCTAssertFalse(announcements.notes.isEmpty)
        XCTAssertFalse(announcements.inbox.isEmpty)
    }

    func testLocalHomeworkCompletionPersists() {
        let suite = "hu.kretastudent.tests.hw.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let item = HomeworkItem(subjectId: 1, eventId: 42, subjectName: "Matematika", text: "1. feladat", deadlineRaw: "2026-12-10T08:00:00")
        let store = LocalHomeworkStore(defaults: defaults)
        XCTAssertFalse(store.isCompleted(item))
        store.toggle(item)
        XCTAssertTrue(store.isCompleted(item))

        let reloaded = LocalHomeworkStore(defaults: defaults)
        XCTAssertTrue(reloaded.isCompleted(item))
    }
}
