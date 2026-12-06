import XCTest
@testable import KretaStudent

@MainActor
final class LocalizationTests: XCTestCase {
    func testDeviceLanguageDetectionAndHungarianFallback() {
        XCTAssertEqual(AppLanguage.detect(from: ["hu-HU", "en-US"]), .hungarian)
        XCTAssertEqual(AppLanguage.detect(from: ["en-GB", "hu-HU"]), .english)
        XCTAssertEqual(AppLanguage.detect(from: ["de-DE", "fr-FR"]), .hungarian)
        XCTAssertEqual(AppLanguage.detect(from: []), .hungarian)
    }

    func testManualLanguageOverridePersistsAndUpdatesImmediately() {
        let suiteName = "hu.kretastudent.tests.l10n.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let manager = LocalizationManager(defaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(manager.language, .english)

        manager.setLanguage(.hungarian)
        XCTAssertEqual(manager.language, .hungarian)

        // New instance with same defaults restores manual Hungarian selection even on an English device
        let restored = LocalizationManager(defaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(restored.language, .hungarian)
    }

    func testLocalizedStringsExistInBothHungarianAndEnglishBundles() {
        let manager = LocalizationManager(defaults: UserDefaults(suiteName: UUID().uuidString)!, preferredLanguages: ["hu-HU"])
        let sampleKeys = [
            "tab.dashboard", "tab.timetable", "tab.grades", "tab.homework", "tab.more",
            "settings.language", "error.sessionExpired", "login.signInOfficial"
        ]

        manager.setLanguage(.hungarian)
        for key in sampleKeys {
            XCTAssertNotEqual(manager.t(key), key, "Missing HU translation for \(key)")
        }

        manager.setLanguage(.english)
        for key in sampleKeys {
            XCTAssertNotEqual(manager.t(key), key, "Missing EN translation for \(key)")
        }
    }
}
