import Foundation

/// Supported application languages (strictly Hungarian and English).
/// Hungarian is the default fallback language when the device language is unsupported.
public enum AppLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case hungarian = "hu"
    case english = "en"

    public var id: String { rawValue }

    public var nativeDisplayName: String {
        switch self {
        case .hungarian: return "Magyar"
        case .english: return "English"
        }
    }

    public var locale: Locale {
        switch self {
        case .hungarian: return Locale(identifier: "hu_HU")
        case .english: return Locale(identifier: "en_US")
        }
    }

    /// Detects initial language from iOS preferred languages; defaults to Hungarian if unsupported.
    public static func detect(from preferredLanguages: [String] = Locale.preferredLanguages) -> AppLanguage {
        for tag in preferredLanguages {
            let normalized = tag.lowercased()
            if normalized == "hu" || normalized.hasPrefix("hu-") || normalized.hasPrefix("hu_") {
                return .hungarian
            }
            if normalized == "en" || normalized.hasPrefix("en-") || normalized.hasPrefix("en_") {
                return .english
            }
        }
        return .hungarian
    }
}
