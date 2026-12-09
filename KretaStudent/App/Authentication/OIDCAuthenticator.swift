import Foundation

public struct OIDCAuthResult: Equatable, Sendable {
    public let portalCookies: [StoredCookie]
    public let bffCookies: [StoredCookie]

    public init(portalCookies: [StoredCookie], bffCookies: [StoredCookie] = []) {
        self.portalCookies = portalCookies
        self.bffCookies = bffCookies
    }
}

public enum OIDCAuthError: Error, Equatable, Sendable {
    case invalidCredentials
    case requiresInteractiveWebLogin
    case networkFailure(String)
    case unexpectedResponse(String)
}

public protocol KretaOIDCAuthenticating: Sendable {
    func authenticate(
        instituteCode: String,
        username: String,
        password: String
    ) async throws -> OIDCAuthResult
}

/// Performs the verified KRÉTA Web Portal OpenID Connect Authorization Code (`form_post`) flow
/// over an isolated ephemeral `URLSession`, obtaining fresh `kreta.application` (and best-effort `bff`)
/// session cookies without requiring the user to interact with the KRÉTA website.
///
/// Safety guarantees:
/// - Never logs passwords, cookies, or tokens.
/// - Never attempts to bypass CAPTCHAs, MFA, or interactive challenges; detects them and throws
///   `.requiresInteractiveWebLogin` so the UI falls back to `WebOIDCLoginView`.
/// - Strictly verifies HTTPS `*.e-kreta.hu` hosts before submitting credentials.
public final class KretaOIDCAuthenticator: KretaOIDCAuthenticating, @unchecked Sendable {
    private static let browserUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Mobile/15E148 Safari/604.1"

    private let protocolClasses: [AnyClass]?

    public init(protocolClasses: [AnyClass]? = nil) {
        self.protocolClasses = protocolClasses
    }

    public func authenticate(
        instituteCode: String,
        username: String,
        password: String
    ) async throws -> OIDCAuthResult {
        let trimmedCode = instituteCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmedUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedCode.isEmpty, !trimmedUser.isEmpty, !password.isEmpty else {
            throw OIDCAuthError.invalidCredentials
        }
        guard let portalStartURL = URL(string: "https://\(trimmedCode).e-kreta.hu/") else {
            throw OIDCAuthError.unexpectedResponse("Invalid institute URL")
        }

        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 25
        config.timeoutIntervalForResource = 45
        if let protocolClasses {
            config.protocolClasses = protocolClasses
        }

        let cookieJar = InMemoryCookieJar()
        let delegate = NoRedirectDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        // Step 1: GET https://<institute>.e-kreta.hu/ -> follow redirects to idp.e-kreta.hu/Account/Login
        let (loginPageData, loginPageResponse) = try await followRedirects(
            startingAt: portalStartURL,
            session: session,
            cookieJar: cookieJar,
            maxHops: 10
        )

        let loginPageURL = loginPageResponse.url ?? portalStartURL
        let loginHTML = String(data: loginPageData, encoding: .utf8) ?? ""

        // If already redirected straight into an OIDC callback form (e.g., active SSO), complete it directly
        if let callbackForm = Self.parseOIDCCallbackForm(from: loginHTML, baseURL: loginPageURL) {
            return try await completeCallbackForm(
                callbackForm,
                instituteCode: trimmedCode,
                session: session,
                cookieJar: cookieJar
            )
        }

        // Detect CAPTCHA / MFA / unexpected anti-bot page and fall back to interactive WebView
        if Self.requiresInteractiveChallenge(html: loginHTML, url: loginPageURL) {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        guard let loginHost = loginPageURL.host?.lowercased(),
              loginHost == "idp.e-kreta.hu" || loginHost.hasSuffix(".e-kreta.hu") else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        guard let verificationToken = Self.extractInputValue(named: "__RequestVerificationToken", in: loginHTML) else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        let returnUrl = Self.extractInputValue(named: "ReturnUrl", in: loginHTML)
            ?? Self.queryParameter(named: "ReturnUrl", from: loginPageURL)
            ?? ""
        let loginType = Self.extractInputValue(named: "loginType", in: loginHTML) ?? "Kreta"
        let isTemporary = Self.extractInputValue(named: "IsTemporaryLogin", in: loginHTML) ?? "False"

        let formActionRaw = Self.extractFormAction(in: loginHTML) ?? "/account/login"
        guard let postURL = URL(string: formActionRaw, relativeTo: loginPageURL)?.absoluteURL,
              let postHost = postURL.host?.lowercased(),
              postURL.scheme?.lowercased() == "https",
              postHost == "idp.e-kreta.hu" || postHost.hasSuffix(".e-kreta.hu") else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        // Step 2: POST credentials to idp.e-kreta.hu/account/login
        let formFields: [(String, String)] = [
            ("ReturnUrl", returnUrl),
            ("IsTemporaryLogin", isTemporary),
            ("InstituteCode", trimmedCode),
            ("UserName", trimmedUser),
            ("Password", password),
            ("loginType", loginType),
            ("__RequestVerificationToken", verificationToken)
        ]

        var loginPost = URLRequest(url: postURL)
        loginPost.httpMethod = "POST"
        loginPost.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
        loginPost.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        loginPost.setValue(loginPageURL.absoluteString, forHTTPHeaderField: "Referer")
        loginPost.httpBody = Self.formURLEncoded(formFields).data(using: .utf8)

        let (postData, postResponse) = try await performRequest(loginPost, session: session, cookieJar: cookieJar)

        // Check if IDP returned 200 on the login page (wrong username/password or interactive challenge)
        if postResponse.statusCode == 200 {
            let postHTML = String(data: postData, encoding: .utf8) ?? ""
            if Self.requiresInteractiveChallenge(html: postHTML, url: postResponse.url ?? postURL) {
                throw OIDCAuthError.requiresInteractiveWebLogin
            }
            if let callbackForm = Self.parseOIDCCallbackForm(from: postHTML, baseURL: postResponse.url ?? postURL) {
                return try await completeCallbackForm(
                    callbackForm,
                    instituteCode: trimmedCode,
                    session: session,
                    cookieJar: cookieJar
                )
            }
            throw OIDCAuthError.invalidCredentials
        }

        guard (300...399).contains(postResponse.statusCode),
              let location = postResponse.value(forHTTPHeaderField: "Location"),
              let nextURL = URL(string: location, relativeTo: postResponse.url ?? postURL)?.absoluteURL else {
            throw OIDCAuthError.unexpectedResponse("HTTP \(postResponse.statusCode)")
        }

        // Step 3: Follow redirect to /connect/authorize/callback?...
        let (callbackData, callbackResponse) = try await followRedirects(
            startingAt: nextURL,
            session: session,
            cookieJar: cookieJar,
            maxHops: 10
        )

        let callbackURL = callbackResponse.url ?? nextURL
        let callbackHTML = String(data: callbackData, encoding: .utf8) ?? ""

        if Self.requiresInteractiveChallenge(html: callbackHTML, url: callbackURL) {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        // Step 4: Parse OIDC form_post (code, scope, state, session_state) and POST back to tenant portal
        if let callbackForm = Self.parseOIDCCallbackForm(from: callbackHTML, baseURL: callbackURL) {
            return try await completeCallbackForm(
                callbackForm,
                instituteCode: trimmedCode,
                session: session,
                cookieJar: cookieJar
            )
        }

        // If cookies already contain kreta.application after redirect, return them directly
        let extracted = Self.extractCookies(from: cookieJar, instituteCode: trimmedCode)
        if extracted.portalCookies.contains(where: { $0.name == "kreta.application" }) {
            return extracted
        }

        throw OIDCAuthError.requiresInteractiveWebLogin
    }

    // MARK: - Callback Completion & Best-Effort BFF SSO

    private struct CallbackForm {
        let actionURL: URL
        let fields: [(String, String)]
    }

    private func completeCallbackForm(
        _ form: CallbackForm,
        instituteCode: String,
        session: URLSession,
        cookieJar: InMemoryCookieJar
    ) async throws -> OIDCAuthResult {
        var callbackPost = URLRequest(url: form.actionURL)
        callbackPost.httpMethod = "POST"
        callbackPost.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
        callbackPost.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        callbackPost.httpBody = Self.formURLEncoded(form.fields).data(using: .utf8)

        let (_, response) = try await performRequest(callbackPost, session: session, cookieJar: cookieJar)

        if (300...399).contains(response.statusCode),
           let loc = response.value(forHTTPHeaderField: "Location"),
           let next = URL(string: loc, relativeTo: response.url ?? form.actionURL)?.absoluteURL {
            _ = try? await followRedirects(
                startingAt: next,
                session: session,
                cookieJar: cookieJar,
                maxHops: 6
            )
        }

        // Best-effort silent SSO for eÜgyintézés BFF inbox messages using the active idp.application cookie
        if let bffLoginURL = URL(string: "https://eugyintezes.e-kreta.hu/api/bff/login?returnUrl=/uzenetek") {
            _ = try? await followRedirects(
                startingAt: bffLoginURL,
                session: session,
                cookieJar: cookieJar,
                maxHops: 8
            )
        }

        let extracted = Self.extractCookies(from: cookieJar, instituteCode: instituteCode)
        guard extracted.portalCookies.contains(where: { $0.name == "kreta.application" }) else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }
        return extracted
    }

    // MARK: - HTTP Redirect Runner

    private func followRedirects(
        startingAt url: URL,
        session: URLSession,
        cookieJar: InMemoryCookieJar,
        maxHops: Int
    ) async throws -> (Data, HTTPURLResponse) {
        var currentURL = url
        for _ in 0..<maxHops {
            var req = URLRequest(url: currentURL)
            req.httpMethod = "GET"
            req.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")

            let (data, response) = try await performRequest(req, session: session, cookieJar: cookieJar)

            if (300...399).contains(response.statusCode),
               let location = response.value(forHTTPHeaderField: "Location"),
               let next = URL(string: location, relativeTo: response.url ?? currentURL)?.absoluteURL {
                currentURL = next
                continue
            }
            return (data, response)
        }
        throw OIDCAuthError.unexpectedResponse("Too many redirects")
    }

    private func performRequest(
        _ request: URLRequest,
        session: URLSession,
        cookieJar: InMemoryCookieJar
    ) async throws -> (Data, HTTPURLResponse) {
        var mutableRequest = request
        if let url = mutableRequest.url {
            let cookies = cookieJar.cookies(for: url)
            if !cookies.isEmpty {
                let headers = HTTPCookie.requestHeaderFields(with: cookies)
                for (k, v) in headers {
                    mutableRequest.setValue(v, forHTTPHeaderField: k)
                }
            }
        }

        let data: Data
        let urlResponse: URLResponse
        do {
            (data, urlResponse) = try await session.data(for: mutableRequest)
        } catch {
            throw OIDCAuthError.networkFailure(error.localizedDescription)
        }

        guard let http = urlResponse as? HTTPURLResponse else {
            throw OIDCAuthError.unexpectedResponse("Non-HTTP response")
        }

        if let responseURL = http.url ?? mutableRequest.url,
           let headerFields = http.allHeaderFields as? [String: String] {
            let received = HTTPCookie.cookies(withResponseHeaderFields: headerFields, for: responseURL)
            cookieJar.store(received)
        }

        return (data, http)
    }

    // MARK: - HTML & Cookie Helpers

    private static func extractCookies(from jar: InMemoryCookieJar, instituteCode: String) -> OIDCAuthResult {
        let targetHost = "\(instituteCode.lowercased()).e-kreta.hu"
        let allCookies = jar.allCookies

        let portalCookies = allCookies
            .filter {
                let d = $0.domain.lowercased()
                return d.contains(targetHost) || d == "e-kreta.hu" || d == ".e-kreta.hu"
            }
            .map { StoredCookie(name: $0.name, value: $0.value, domain: $0.domain, path: $0.path) }

        let bffCookies = allCookies
            .filter { $0.domain.lowercased().contains("eugyintezes.e-kreta.hu") }
            .map { StoredCookie(name: $0.name, value: $0.value, domain: $0.domain, path: $0.path) }

        return OIDCAuthResult(portalCookies: portalCookies, bffCookies: bffCookies)
    }

    static func requiresInteractiveChallenge(html: String, url: URL) -> Bool {
        let lowerPath = url.path.lowercased()
        if lowerPath.contains("twofactor") || lowerPath.contains("mfa") || lowerPath.contains("changepassword") {
            return true
        }
        let lowerHTML = html.lowercased()
        let challengeMarkers = [
            "g-recaptcha",
            "h-captcha",
            "cf-turnstile",
            "captcha",
            "twofactorcode",
            "authenticatorcode"
        ]
        return challengeMarkers.contains { lowerHTML.contains($0) }
    }

    private static func parseOIDCCallbackForm(from html: String, baseURL: URL) -> CallbackForm? {
        guard let code = extractInputValue(named: "code", in: html), !code.isEmpty else {
            return nil
        }
        guard let actionRaw = extractFormAction(in: html),
              let actionURL = URL(string: actionRaw, relativeTo: baseURL)?.absoluteURL else {
            return nil
        }

        var fields: [(String, String)] = [("code", code)]
        for fieldName in ["scope", "state", "session_state", "id_token"] {
            if let val = extractInputValue(named: fieldName, in: html) {
                fields.append((fieldName, val))
            }
        }
        return CallbackForm(actionURL: actionURL, fields: fields)
    }

    static func extractInputValue(named name: String, in html: String) -> String? {
        let escapedName = NSRegularExpression.escapedPattern(for: name)
        let patterns = [
            #"<input\b[^>]*\bname\s*=\s*["']\#(escapedName)["'][^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*>"#,
            #"<input\b[^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*\bname\s*=\s*["']\#(escapedName)["'][^>]*>"#
        ]
        let nsRange = NSRange(html.startIndex..., in: html)
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: html, range: nsRange),
               match.numberOfRanges >= 2,
               let range = Range(match.range(at: 1), in: html) {
                return HTMLUtilities.decodeEntities(String(html[range]))
            }
        }
        return nil
    }

    static func extractFormAction(in html: String) -> String? {
        let pattern = #"<form\b[^>]*\baction\s*=\s*["']([^"']+)["'][^>]*>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return HTMLUtilities.decodeEntities(String(html[range]))
    }

    private static func queryParameter(named name: String, from url: URL) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame })?
            .value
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
}

private final class InMemoryCookieJar: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: HTTPCookie] = [:]

    func store(_ cookies: [HTTPCookie]) {
        lock.lock()
        defer { lock.unlock() }
        for cookie in cookies {
            let key = "\(cookie.domain.lowercased())|\(cookie.path)|\(cookie.name)"
            storage[key] = cookie
        }
    }

    var allCookies: [HTTPCookie] {
        lock.lock()
        defer { lock.unlock() }
        return Array(storage.values)
    }

    func cookies(for url: URL) -> [HTTPCookie] {
        guard let host = url.host?.lowercased() else { return [] }
        let path = url.path.isEmpty ? "/" : url.path
        let isHTTPS = url.scheme?.lowercased() == "https"
        let now = Date()

        lock.lock()
        defer { lock.unlock() }
        return storage.values.filter { cookie in
            if let expires = cookie.expiresDate, expires < now {
                return false
            }
            if cookie.isSecure && !isHTTPS {
                return false
            }
            let domain = cookie.domain.lowercased()
            let domainMatches: Bool
            if domain.hasPrefix(".") {
                let bare = String(domain.dropFirst())
                domainMatches = host == bare || host.hasSuffix(domain)
            } else {
                domainMatches = host == domain || host.hasSuffix(".\(domain)")
            }
            return domainMatches && path.hasPrefix(cookie.path)
        }
    }
}

private final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
