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

    func testExtractsRewrittenSideloadAppGroupFromMobileProvision() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Entitlements</key>
            <dict>
                <key>com.apple.security.application-groups</key>
                <array>
                    <string>group.hu.kretastudent.app.ABC123XYZ9</string>
                </array>
            </dict>
        </dict>
        </plist>
        """
        // Wrap in simulated binary CMS header/trailer bytes like a real embedded.mobileprovision
        var raw = Data([0x30, 0x82, 0x05, 0x01, 0x00, 0xFF])
        raw.append(xml.data(using: .utf8)!)
        raw.append(Data([0x31, 0x00, 0xAA, 0xBB]))

        let extracted = KretaWidgetConstants.extractAppGroupID(fromMobileProvisionData: raw)
        XCTAssertEqual(extracted, "group.hu.kretastudent.app.ABC123XYZ9")
    }

    func testExtractsSharedKeychainAccessGroupFromMobileProvision() {
        let wildcardXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Entitlements</key>
            <dict>
                <key>keychain-access-groups</key>
                <array>
                    <string>TEAM999888.*</string>
                </array>
            </dict>
        </dict>
        </plist>
        """
        let resolvedWildcard = KretaWidgetConstants.extractKeychainAccessGroup(
            fromMobileProvisionData: wildcardXML.data(using: .utf8)!
        )
        XCTAssertEqual(resolvedWildcard, "TEAM999888.hu.kretastudent.widget.shared")

        let explicitXML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0">
        <dict>
            <key>Entitlements</key>
            <dict>
                <key>keychain-access-groups</key>
                <array>
                    <string>TEAM999888.hu.kretastudent.widget.shared</string>
                </array>
            </dict>
        </dict>
        </plist>
        """
        let resolvedExplicit = KretaWidgetConstants.extractKeychainAccessGroup(
            fromMobileProvisionData: explicitXML.data(using: .utf8)!
        )
        XCTAssertEqual(resolvedExplicit, "TEAM999888.hu.kretastudent.widget.shared")
    }

    func testPreviewSampleHasLiveLessonAtAnyTimeOfDay() {
        let afternoon = WidgetScheduleResolver.budapestCalendar.date(
            from: DateComponents(year: 2026, month: 12, day: 9, hour: 16, minute: 0)
        )!
        let sample = WidgetSnapshot.previewSample(referenceDate: afternoon, languageCode: "en")
        XCTAssertNotNil(WidgetScheduleResolver.currentLesson(in: sample.lessons, at: afternoon))
        XCTAssertNotNil(WidgetScheduleResolver.nextLesson(in: sample.lessons, at: afternoon))
    }

    func testFileBackedSharedContainerRoundtripAndClear() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("KretaWidgetFileTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storeWriter = WidgetSnapshotStore(
            appGroupID: "group.hu.kretastudent.app.TESTTEAM",
            sharedDirectoryURL: tempDir,
            defaults: defaults,
            reloadTimelines: {}
        )
        let sample = WidgetSnapshot.previewSample(languageCode: "en")
        storeWriter.save(sample)

        // Separate reader with a fresh empty UserDefaults suite proves it reads from the shared file
        let readerSuite = "hu.kretastudent.tests.widgets.reader.\(UUID().uuidString)"
        let readerDefaults = UserDefaults(suiteName: readerSuite)!
        defer { readerDefaults.removePersistentDomain(forName: readerSuite) }

        let storeReader = WidgetSnapshotStore(
            appGroupID: "group.hu.kretastudent.app.TESTTEAM",
            sharedDirectoryURL: tempDir,
            defaults: readerDefaults,
            reloadTimelines: {}
        )
        let loaded = storeReader.load()
        XCTAssertEqual(loaded?.studentFirstName, "Anna")
        XCTAssertEqual(loaded?.languageCode, "en")
        XCTAssertTrue(storeReader.isSharedAppGroupActive)

        storeWriter.clear()
        XCTAssertNil(storeReader.load())
    }
}
