import Foundation
import SwiftUI

/// Manages runtime localization across the entire SwiftUI hierarchy without requiring an app restart.
@MainActor
public final class LocalizationManager: ObservableObject {
    private static let storageKey = "hu.kretastudent.selectedLanguage"

    @Published public private(set) var language: AppLanguage
    private let defaults: UserDefaults
    private let bundle: Bundle

    public init(
        defaults: UserDefaults = .standard,
        preferredLanguages: [String] = Locale.preferredLanguages,
        bundle: Bundle = .main
    ) {
        self.defaults = defaults
        self.bundle = bundle
        if let saved = defaults.string(forKey: Self.storageKey),
           let parsed = AppLanguage(rawValue: saved) {
            self.language = parsed
        } else {
            self.language = AppLanguage.detect(from: preferredLanguages)
        }
    }

    public var locale: Locale { language.locale }

    public func setLanguage(_ newLanguage: AppLanguage) {
        guard language != newLanguage else { return }
        language = newLanguage
        defaults.set(newLanguage.rawValue, forKey: Self.storageKey)
    }

    public func resetToDeviceLanguage(preferredLanguages: [String] = Locale.preferredLanguages) {
        defaults.removeObject(forKey: Self.storageKey)
        language = AppLanguage.detect(from: preferredLanguages)
    }

    /// Resolves localized string from the active `.lproj` bundle at runtime.
    public func t(_ key: String) -> String {
        if let path = bundle.path(forResource: language.rawValue, ofType: "lproj"),
           let langBundle = Bundle(path: path) {
            let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
            if value != "__MISSING__" {
                return value
            }
        }
        // Fallback to Hungarian bundle if key is missing in active bundle
        if language != .hungarian,
           let huPath = bundle.path(forResource: "hu", ofType: "lproj"),
           let huBundle = Bundle(path: huPath) {
            let value = huBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
            if value != "__MISSING__" {
                return value
            }
        }
        return key
    }

    public func t(_ key: String, _ args: CVarArg...) -> String {
        let format = t(key)
        return String(format: format, locale: locale, arguments: args)
    }
}
