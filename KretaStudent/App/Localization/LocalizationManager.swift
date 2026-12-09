import Foundation
import SwiftUI

/// Manages runtime localization across the entire SwiftUI hierarchy without requiring an app restart.
/// Caches resolved `.lproj` bundles and string lookups in memory to eliminate filesystem probes on every render.
@MainActor
public final class LocalizationManager: ObservableObject {
    private static let storageKey = "hu.kretastudent.selectedLanguage"

    @Published public private(set) var language: AppLanguage {
        didSet {
            rebuildBundleCache()
        }
    }
    private let defaults: UserDefaults
    private let bundle: Bundle
    private var activeBundle: Bundle?
    private var fallbackHungarianBundle: Bundle?
    private var stringCache: [String: String] = [:]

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
        if let huPath = bundle.path(forResource: "hu", ofType: "lproj") {
            self.fallbackHungarianBundle = Bundle(path: huPath)
        }
        rebuildBundleCache()
    }

    public var locale: Locale { language.locale }

    public func setLanguage(_ newLanguage: AppLanguage) {
        guard language != newLanguage else { return }
        language = newLanguage
        defaults.set(newLanguage.rawValue, forKey: Self.storageKey)
        WidgetSnapshotStore.shared.updateLanguage(newLanguage.rawValue)
    }

    public func resetToDeviceLanguage(preferredLanguages: [String] = Locale.preferredLanguages) {
        defaults.removeObject(forKey: Self.storageKey)
        language = AppLanguage.detect(from: preferredLanguages)
        WidgetSnapshotStore.shared.updateLanguage(language.rawValue)
    }

    /// Resolves localized string from the cached `.lproj` bundle in O(1) after first lookup.
    public func t(_ key: String) -> String {
        if let cached = stringCache[key] {
            return cached
        }

        let resolved: String
        if let langBundle = activeBundle {
            let value = langBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
            if value != "__MISSING__" {
                resolved = value
            } else if language != .hungarian,
                      let huBundle = fallbackHungarianBundle {
                let huValue = huBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
                resolved = huValue != "__MISSING__" ? huValue : key
            } else {
                resolved = key
            }
        } else if language != .hungarian,
                  let huBundle = fallbackHungarianBundle {
            let huValue = huBundle.localizedString(forKey: key, value: "__MISSING__", table: "Localizable")
            resolved = huValue != "__MISSING__" ? huValue : key
        } else {
            resolved = key
        }

        stringCache[key] = resolved
        return resolved
    }

    public func t(_ key: String, _ args: CVarArg...) -> String {
        let format = t(key)
        return String(format: format, locale: locale, arguments: args)
    }

    private func rebuildBundleCache() {
        stringCache.removeAll(keepingCapacity: true)
        if let path = bundle.path(forResource: language.rawValue, ofType: "lproj") {
            activeBundle = Bundle(path: path)
        } else {
            activeBundle = nil
        }
    }
}
