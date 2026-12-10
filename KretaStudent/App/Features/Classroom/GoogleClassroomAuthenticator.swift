import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

// MARK: - OAuth Token & Error Models

public struct GoogleOAuthTokens: Equatable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresAt: Date

    public init(accessToken: String, refreshToken: String? = nil, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }
}

public enum GoogleOAuthError: Error, Equatable, Sendable {
    case invalidClientId
    case cancelled
    case stateMismatch
    case adminPolicyEnforced
    case accessDenied
    case refreshTokenExpired
    case oauthError(String, String?)
    case networkFailure(String)
    case invalidResponse
}

public protocol GoogleClassroomAuthenticating: Sendable {
    func signIn(clientId: String) async throws -> GoogleOAuthTokens
    func refreshAccessToken(clientId: String, refreshToken: String) async throws -> GoogleOAuthTokens
}

// MARK: - Google OAuth 2.0 (iOS PKCE S256 + Refresh Token) Authenticator

/// Implements persistent Google Classroom OAuth 2.0 authentication on iOS using PKCE (`S256`)
/// and `ASWebAuthenticationSession` with a user-supplied Google Cloud **iOS** Client ID
/// (`<prefix>.apps.googleusercontent.com`).
///
/// - Requires no `client_secret` and no hardcoded URL scheme in `Info.plist`.
/// - Dynamically derives `callbackURLScheme = "com.googleusercontent.apps.<prefix>"` and
///   `redirect_uri = "com.googleusercontent.apps.<prefix>:/oauth2redirect/google"`.
/// - Requests offline access (`access_type=offline`, `prompt=consent`) so a long-lived
///   `refresh_token` is issued and stored in Apple's iOS Keychain for silent renewal.
public final class GoogleClassroomAuthenticator: GoogleClassroomAuthenticating, @unchecked Sendable {
    public static let authEndpoint = "https://accounts.google.com/o/oauth2/v2/auth"
    public static let tokenEndpoint = URL(string: "https://oauth2.googleapis.com/token")!
    public static let classroomScopes =
        "https://www.googleapis.com/auth/classroom.courses.readonly https://www.googleapis.com/auth/classroom.coursework.me.readonly"

    private let session: URLSession

    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 25
            config.timeoutIntervalForResource = 45
            self.session = URLSession(configuration: config)
        }
    }

    // MARK: - Client ID & Redirect URI Helpers

    public struct ParsedClientID: Equatable, Sendable {
        public let normalizedClientId: String
        public let prefix: String
        public let callbackURLScheme: String
        public let redirectURI: String
    }

    /// Normalizes and validates a Google Cloud iOS Client ID (`<prefix>.apps.googleusercontent.com`)
    /// and computes the reversed-client-ID callback scheme and redirect URI.
    public static func parseClientID(_ raw: String) -> ParsedClientID? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = ".apps.googleusercontent.com"
        guard trimmed.lowercased().hasSuffix(suffix) else { return nil }

        let prefixEnd = trimmed.index(trimmed.endIndex, offsetBy: -suffix.count)
        let prefix = String(trimmed[..<prefixEnd])
        guard !prefix.isEmpty else { return nil }

        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        guard prefix.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }

        let normalized = "\(prefix)\(suffix)"
        let scheme = "com.googleusercontent.apps.\(prefix)"
        let redirect = "\(scheme):/oauth2redirect/google"
        return ParsedClientID(
            normalizedClientId: normalized,
            prefix: prefix,
            callbackURLScheme: scheme,
            redirectURI: redirect
        )
    }

    // MARK: - PKCE & Authorization URL Construction

    public static func generateCodeVerifier() -> String {
        randomBase64URL(byteCount: 32)
    }

    public static func generateState() -> String {
        randomBase64URL(byteCount: 16)
    }

    public static func codeChallenge(for verifier: String) -> String {
        let digest = SHA256.hash(data: Data(verifier.utf8))
        return base64URLEncode(Data(digest))
    }

    public static func buildAuthorizationURL(
        parsedClient: ParsedClientID,
        codeChallenge: String,
        state: String
    ) -> URL? {
        guard var components = URLComponents(string: authEndpoint) else { return nil }
        components.queryItems = [
            URLQueryItem(name: "client_id", value: parsedClient.normalizedClientId),
            URLQueryItem(name: "redirect_uri", value: parsedClient.redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: classroomScopes),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent")
        ]
        return components.url
    }

    public static func parseCallbackURL(_ url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func param(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value
        }

        if let errorCode = param("error"), !errorCode.isEmpty {
            let desc = param("error_description")
            switch errorCode.lowercased() {
            case "admin_policy_enforced":
                throw GoogleOAuthError.adminPolicyEnforced
            case "access_denied":
                throw GoogleOAuthError.accessDenied
            default:
                throw GoogleOAuthError.oauthError(errorCode, desc)
            }
        }

        guard let returnedState = param("state"), returnedState == expectedState else {
            throw GoogleOAuthError.stateMismatch
        }

        guard let code = param("code"), !code.isEmpty else {
            throw GoogleOAuthError.invalidResponse
        }

        return code
    }

    // MARK: - Interactive OAuth Sign-In

    public func signIn(clientId: String) async throws -> GoogleOAuthTokens {
        guard let parsed = Self.parseClientID(clientId) else {
            throw GoogleOAuthError.invalidClientId
        }

        let verifier = Self.generateCodeVerifier()
        let challenge = Self.codeChallenge(for: verifier)
        let state = Self.generateState()

        guard let authURL = Self.buildAuthorizationURL(
            parsedClient: parsed,
            codeChallenge: challenge,
            state: state
        ) else {
            throw GoogleOAuthError.invalidClientId
        }

        let callbackURL = try await runWebAuthSession(
            authURL: authURL,
            callbackURLScheme: parsed.callbackURLScheme
        )

        let authCode = try Self.parseCallbackURL(callbackURL, expectedState: state)

        return try await exchangeCodeForTokens(
            code: authCode,
            codeVerifier: verifier,
            clientId: parsed.normalizedClientId,
            redirectURI: parsed.redirectURI
        )
    }

    // MARK: - Token Exchange & Refresh

    public func exchangeCodeForTokens(
        code: String,
        codeVerifier: String,
        clientId: String,
        redirectURI: String,
        now: Date = Date()
    ) async throws -> GoogleOAuthTokens {
        let fields: [(String, String)] = [
            ("grant_type", "authorization_code"),
            ("code", code),
            ("code_verifier", codeVerifier),
            ("client_id", clientId),
            ("redirect_uri", redirectURI)
        ]
        return try await postTokenRequest(fields: fields, now: now)
    }

    public func refreshAccessToken(
        clientId: String,
        refreshToken: String
    ) async throws -> GoogleOAuthTokens {
        try await refreshAccessToken(clientId: clientId, refreshToken: refreshToken, now: Date())
    }

    public func refreshAccessToken(
        clientId: String,
        refreshToken: String,
        now: Date
    ) async throws -> GoogleOAuthTokens {
        guard let parsed = Self.parseClientID(clientId) else {
            throw GoogleOAuthError.invalidClientId
        }
        let trimmedRefresh = refreshToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRefresh.isEmpty else {
            throw GoogleOAuthError.refreshTokenExpired
        }

        let fields: [(String, String)] = [
            ("grant_type", "refresh_token"),
            ("client_id", parsed.normalizedClientId),
            ("refresh_token", trimmedRefresh)
        ]
        return try await postTokenRequest(fields: fields, now: now)
    }

    // MARK: - Private Network & ASWebAuthenticationSession Helpers

    private func postTokenRequest(
        fields: [(String, String)],
        now: Date
    ) async throws -> GoogleOAuthTokens {
        var request = URLRequest(url: Self.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = Self.formURLEncoded(fields).data(using: .utf8)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw GoogleOAuthError.networkFailure(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw GoogleOAuthError.networkFailure("Non-HTTP response")
        }

        if !(200...299).contains(http.statusCode) {
            if let errPayload = try? JSONDecoder().decode(TokenErrorPayload.self, from: data),
               let code = errPayload.error {
                switch code.lowercased() {
                case "invalid_grant":
                    throw GoogleOAuthError.refreshTokenExpired
                case "admin_policy_enforced":
                    throw GoogleOAuthError.adminPolicyEnforced
                case "access_denied":
                    throw GoogleOAuthError.accessDenied
                case "invalid_client":
                    throw GoogleOAuthError.invalidClientId
                default:
                    throw GoogleOAuthError.oauthError(code, errPayload.error_description)
                }
            }
            throw GoogleOAuthError.invalidResponse
        }

        guard let decoded = try? JSONDecoder().decode(TokenSuccessPayload.self, from: data),
              !decoded.access_token.isEmpty else {
            throw GoogleOAuthError.invalidResponse
        }

        let expiresIn = max(60, decoded.expires_in ?? 3600)
        return GoogleOAuthTokens(
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: now.addingTimeInterval(TimeInterval(expiresIn))
        )
    }

    @MainActor
    private func runWebAuthSession(authURL: URL, callbackURLScheme: String) async throws -> URL {
        let contextProvider = WebAuthPresentationContextProvider()
        return try await withCheckedThrowingContinuation { continuation in
            let authSession = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: callbackURLScheme
            ) { callbackURL, error in
                // Keep contextProvider strongly retained until session completes
                _ = contextProvider
                if let error {
                    let nsErr = error as NSError
                    if nsErr.domain == ASWebAuthenticationSessionErrorDomain,
                       nsErr.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
                        continuation.resume(throwing: GoogleOAuthError.cancelled)
                    } else {
                        continuation.resume(throwing: GoogleOAuthError.networkFailure(error.localizedDescription))
                    }
                    return
                }
                guard let callbackURL else {
                    continuation.resume(throwing: GoogleOAuthError.invalidResponse)
                    return
                }
                continuation.resume(returning: callbackURL)
            }
            authSession.presentationContextProvider = contextProvider
            authSession.prefersEphemeralWebBrowserSession = false
            if !authSession.start() {
                continuation.resume(throwing: GoogleOAuthError.invalidResponse)
            }
        }
    }

    private static func randomBase64URL(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return base64URLEncode(Data(bytes))
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formURLEncoded(_ pairs: [(String, String)]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return pairs.map { key, value in
            let k = key.addingPercentEncoding(withAllowedCharacters: allowed) ?? key
            let v = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
            return "\(k)=\(v)"
        }.joined(separator: "&")
    }

    private struct TokenSuccessPayload: Decodable {
        let access_token: String
        let expires_in: Int?
        let refresh_token: String?
        let token_type: String?
    }

    private struct TokenErrorPayload: Decodable {
        let error: String?
        let error_description: String?
    }
}

@MainActor
private final class WebAuthPresentationContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return keyWindow
        }
        if let firstWindow = scenes.flatMap(\.windows).first {
            return firstWindow
        }
        return ASPresentationAnchor()
    }
}
