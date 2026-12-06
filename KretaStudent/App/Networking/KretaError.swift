import Foundation

public enum KretaError: Error, Equatable, Sendable {
    case invalidURL
    case sessionExpired
    case networkFailure(String)
    case httpStatus(Int)
    case kendoError(String)
    case decodingFailure(String)
    case cancelled

    @MainActor
    public func localizedMessage(using l10n: LocalizationManager) -> String {
        switch self {
        case .sessionExpired:
            return l10n.t("error.sessionExpired")
        case .networkFailure:
            return l10n.t("error.network")
        case .decodingFailure:
            return l10n.t("error.decoding")
        case .kendoError(let msg):
            return l10n.t("error.server", msg)
        case .httpStatus(let code):
            return l10n.t("error.server", "HTTP \(code)")
        case .invalidURL, .cancelled:
            return l10n.t("error.unknown")
        }
    }
}
