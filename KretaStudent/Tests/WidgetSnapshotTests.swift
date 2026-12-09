import XCTest
@testable import KretaStudent

final class WidgetSnapshotTests: XCTestCase {
    private var defaultsSuiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaultsSuiteName = "hu.kretastudent.tests.widgets.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: defaultsSuiteName)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: defaultsSuiteName)
        super.tearDown()
    }

    func testWidgetSnapshotStoreRoundtripLanguageAndClear() {
        var reloadCount = 0
        let store = WidgetSnapshotStore(defaults: defaults, reloadTimelines: { reloadCount += 1 })

        XCTAssertNil(store.load())

        let sample = WidgetSnapshot.previewSample(languageCode: "hu")
        store.save(sample)
        XCTAssertEqual(reloadCount, 1)

        let loaded = store.load()
        XCTAssertEqual(loaded?.studentFirstName, "Anna")
        XCTAssertEqual(loaded?.lessons.count, 4)
        XCTAssertEqual(loaded?.overallAverage, 4.65)
        XCTAssertEqual(loaded?.languageCode, "hu")

        store.updateLanguage("en")
        XCTAssertEqual(store.load()?.languageCode, "en")
        XCTAssertEqual(store.resolvedLanguageCode(), "en")
        XCTAssertEqual(reloadCount, 2)

        store.clear()
        XCTAssertNil(store.load())
        XCTAssertEqual(reloadCount, 3)
    }

    func testScheduleResolverFindsLiveNextAndBellTimeTimelineDates() {
        let cal = WidgetScheduleResolver.budapestCalendar
        let baseDay = cal.date(from: DateComponents(year: 2026, month: 12, day: 9))!
        func at(_ h: Int, _ m: Int) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: baseDay)!
        }

        let l1 = WidgetLesson(id: 1, subject: "Matematika", classroom: "204", periodNumber: 1, startDate: at(8, 0), endDate: at(8, 45))
        let l2 = WidgetLesson(id: 2, subject: "Fizika", classroom: "301", periodNumber: 2, startDate: at(8, 55), endDate: at(9, 40))
        let cancelled = WidgetLesson(id: 3, subject: "Történelem", periodNumber: 3, startDate: at(9, 55), endDate: at(10, 40), isCancelled: true)
        let lessons = [l1, l2, cancelled]

        // During lesson 1 (08:20)
        let duringL1 = at(8, 20)
        XCTAssertEqual(WidgetScheduleResolver.currentLesson(in: lessons, at: duringL1)?.id, 1)
        XCTAssertEqual(WidgetScheduleResolver.nextLesson(in: lessons, at: duringL1)?.id, 2)
        XCTAssertEqual(l1.progress(at: duringL1), 20.0 / 45.0, accuracy: 0.001)

        // During break (08:50)
        let duringBreak = at(8, 50)
        XCTAssertNil(WidgetScheduleResolver.currentLesson(in: lessons, at: duringBreak))
        XCTAssertEqual(WidgetScheduleResolver.nextLesson(in: lessons, at: duringBreak)?.id, 2)

        // After lesson 2 (09:45) -> cancelled lesson 3 must be skipped
        let afterL2 = at(9, 45)
        XCTAssertNil(WidgetScheduleResolver.nextLesson(in: lessons, at: afterL2))

        // Timeline dates include bell start/end transitions
        let timeline = WidgetScheduleResolver.timelineDates(for: lessons, startingAt: at(7, 50))
        XCTAssertTrue(timeline.contains(at(8, 0)))
        XCTAssertTrue(timeline.contains(at(8, 55)))
    }

    func testWidgetBilingualCopyHungarianAndEnglish() {
        XCTAssertEqual(WidgetCopy.liveNow("hu"), "MOST")
        XCTAssertEqual(WidgetCopy.liveNow("en"), "NOW")
        XCTAssertEqual(WidgetCopy.countdownBadge("hu", days: 0), "Ma")
        XCTAssertEqual(WidgetCopy.countdownBadge("en", days: 0), "Today")
        XCTAssertEqual(WidgetCopy.countdownBadge("hu", days: 1), "Holnap")
        XCTAssertEqual(WidgetCopy.countdownBadge("en", days: 1), "Tomorrow")
    }
}
