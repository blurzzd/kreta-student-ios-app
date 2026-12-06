import XCTest
@testable import KretaStudent

final class ModelDecodingTests: XCTestCase {
    func testTimetableLessonParsesThreeLineTitleAndHandlesMissingFields() throws {
        let json = """
        [
          {
            "id": 1001,
            "datum": "2026-12-07T00:00:00",
            "start": "2026-12-07T08:00:00",
            "end": "2026-12-07T08:45:00",
            "hanyadikora": 1,
            "oraType": 2,
            "Tantargy": "Matematika",
            "Tema": "Másodfokú egyenletek",
            "title": "Matematika-10.A\\nDr. Szabó Péter\\n(204-es terem)",
            "isElmaradt": false,
            "hasHaziFeladat": true,
            "hasBejelentettSzamonkeres": false
          },
          {
            "id": 1002
          }
        ]
        """.data(using: .utf8)!

        let lessons = try JSONDecoder().decode([TimetableLesson].self, from: json)
        XCTAssertEqual(lessons.count, 2)
        XCTAssertEqual(lessons[0].displaySubject, "Matematika")
        XCTAssertEqual(lessons[0].classGroup, "10.A")
        XCTAssertEqual(lessons[0].teacherName, "Dr. Szabó Péter")
        XCTAssertEqual(lessons[0].classroom, "204-es terem")
        XCTAssertEqual(lessons[0].state, .held)
        XCTAssertTrue(lessons[0].hasHomework)

        // Sparse object must never crash
        XCTAssertEqual(lessons[1].id, 1002)
        XCTAssertEqual(lessons[1].displaySubject, "—")
    }

    func testKendoGridHandlesTotalZeroWithPopulatedData() throws {
        let json = """
        {
          "Data": [
            {
              "ID": 1,
              "TanuloId": 999,
              "TantargyId": 2001,
              "TantargyNev": "Matematika",
              "Atlag": 4.5,
              "OsztalyAtlag": 3.9,
              "IsJegyekAtlagaMegjelenik": true,
              "TantargyIsTanulmanyiAtlagbaNemSzamit": false
            }
          ],
          "Total": 0,
          "AggregateResults": null,
          "Errors": null
        }
        """.data(using: .utf8)!

        let grid = try JSONDecoder().decode(KendoGridResponse<SubjectGradeSummary>.self, from: json)
        XCTAssertNil(grid.errors)
        XCTAssertEqual(grid.data.count, 1)
        XCTAssertEqual(grid.data[0].subjectName, "Matematika")
        XCTAssertEqual(grid.data[0].average, 4.5)
    }

    func testAnnouncedExamDecodesStringIDAndEmptyGrid() throws {
        let json = """
        {
          "Data": [
            {
              "ID": "50001",
              "SzamonkeresDatuma": "2026-12-10T00:00:00",
              "TargyNev": "Matematika",
              "TanarNev": "Dr. Szabó Péter",
              "ErtekelesModNev": "Témazáró dolgozat",
              "SzamonkeresMegnevezes": "Egyenletek"
            }
          ],
          "Total": 1,
          "Errors": null
        }
        """.data(using: .utf8)!

        let grid = try JSONDecoder().decode(KendoGridResponse<AnnouncedExam>.self, from: json)
        XCTAssertEqual(grid.data.first?.id, "50001")
        XCTAssertEqual(grid.data.first?.subjectName, "Matematika")

        let emptyData = #"{"Data":[],"Total":0,"Errors":null}"#.data(using: .utf8)!
        let emptyGrid = try JSONDecoder().decode(KendoGridResponse<HomeworkItem>.self, from: emptyData)
        XCTAssertTrue(emptyGrid.data.isEmpty)
    }

    func testAbsenceAndDelaySummaryCalculation() throws {
        let json = """
        {
          "Data": [
            {"ID": 1, "MulasztasDatum": "2026-11-18T00:00:00", "MulasztasTipus_DNAME": "Hiányzás", "Igazolt_BOOL": true, "Perc": null},
            {"ID": 2, "MulasztasDatum": "2026-11-20T00:00:00", "MulasztasTipus_DNAME": "Hiányzás", "Igazolt_BOOL": false, "Perc": null},
            {"ID": 3, "MulasztasDatum": "2026-11-21T00:00:00", "MulasztasTipus_DNAME": "Késés", "Igazolt_BOOL": false, "Perc": 8}
          ],
          "Total": 3
        }
        """.data(using: .utf8)!

        let grid = try JSONDecoder().decode(KendoGridResponse<AbsenceItem>.self, from: json)
        let summary = AttendanceSummary(items: grid.data)
        XCTAssertEqual(summary.excusedAbsences, 1)
        XCTAssertEqual(summary.unexcusedAbsences, 1)
        XCTAssertEqual(summary.delayCount, 1)
        XCTAssertEqual(summary.totalDelayMinutes, 8)
    }
}
