import XCTest
@testable import KretaStudent

final class DateParsingTests: XCTestCase {
    func testParsesVariableFractionalISOFormats() {
        XCTAssertNotNil(KretaDateParser.parse("2026-11-30T12:35:00"))
        XCTAssertNotNil(KretaDateParser.parse("2026-12-03T13:19:38.317"))
        XCTAssertNotNil(KretaDateParser.parse("2026-12-03T13:19:38.33"))
        XCTAssertNotNil(KretaDateParser.parse("2026-12-03T13:19:38.3"))
        XCTAssertNotNil(KretaDateParser.parse("2026-11-30"))
        XCTAssertNotNil(KretaDateParser.parse("2026. 11. 30."))
    }

    func testEmptyOrGarbageReturnsNil() {
        XCTAssertNil(KretaDateParser.parse(nil))
        XCTAssertNil(KretaDateParser.parse(""))
        XCTAssertNil(KretaDateParser.parse("not-a-date"))
    }

    func testMondayOfWeekAndWeekDaysCount() {
        let wednesday = KretaDateParser.parse("2026-12-09T10:00:00")!
        let monday = KretaDateParser.mondayOfWeek(containing: wednesday)
        XCTAssertEqual(KretaDateParser.apiDateString(from: monday), "2026-12-07")
        XCTAssertEqual(KretaDateParser.weekDays(startingFrom: monday, count: 5).count, 5)
        XCTAssertFalse(KretaDateParser.weekRangeString(startingFrom: monday, locale: Locale(identifier: "en_US")).isEmpty)
        XCTAssertFalse(KretaDateParser.editorialDateHeader(from: wednesday, locale: Locale(identifier: "hu_HU")).isEmpty)
    }

    func testCalendarDaysAndMinutesBetween() {
        let base = KretaDateParser.parse("2026-12-07T08:00:00")!
        let laterSameDay = KretaDateParser.parse("2026-12-07T08:45:00")!
        let tomorrow = KretaDateParser.parse("2026-12-08T10:00:00")!
        XCTAssertEqual(KretaDateParser.calendarDays(from: base, to: laterSameDay), 0)
        XCTAssertEqual(KretaDateParser.calendarDays(from: base, to: tomorrow), 1)
        XCTAssertEqual(KretaDateParser.minutesBetween(from: base, to: laterSameDay), 45)
    }
}
