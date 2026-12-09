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
/// over an isolated ephemeral `URLSession`, obtaining fresh `kreta.application` (with active
/// `Ellenorzo` role) and best-effort `bff` session cookies without requiring website interaction.
///
/// Mirrors the verified KRÉTA browser capture flow:
/// 1. GET https://<institute>.e-kreta.hu/ -> redirects to idp.e-kreta.hu/Account/Login
/// 2. Best-effort POST idp.e-kreta.hu/account/checkpasswordforwhitespaces
/// 3. POST idp.e-kreta.hu/account/login (with ClientId, InstituteCode, loginType=InstituteLogin, __RequestVerificationToken)
/// 4. Follow authorize/callback -> POST OIDC code/scope/state/session_state form to school portal
/// 5. Best-effort POST /Adminisztracio/SzerepkorValaszto/ChangeRole {"Role":"Ellenorzo"} (captures refreshed cookie)
/// 6. Best-effort silent SSO for eÜgyintézés BFF inbox cookies
///
/// Safety guarantees:
/// - Never logs passwords, cookies, or tokens.
/// - Never attempts to bypass CAPTCHAs, MFA/2FA, or interactive challenges; detects them and throws
///   `.requiresInteractiveWebLogin` so the UI falls back to `WebOIDCLoginView`.
/// - Strictly verifies HTTPS `*.e-kreta.hu` hosts before submitting credentials.
public final class KretaOIDCAuthenticator: KretaOIDCAuthenticating, @unchecked Sendable {
    private static let browserUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Mobile/15E148 Safari/604.1"
    private static let idpOrigin = "https://idp.e-kreta.hu"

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
            maxHops: 12,
            extraHeaders: [
                "Sec-Fetch-Site": "none",
                "Sec-Fetch-Mode": "navigate",
                "Sec-Fetch-User": "?1",
                "Sec-Fetch-Dest": "document"
            ]
        )

        let loginPageURL = loginPageResponse.url ?? portalStartURL
        let loginHTML = String(data: loginPageData, encoding: .utf8) ?? ""

        // If already redirected straight into an OIDC callback form, complete it directly
        if let callbackForm = Self.parseOIDCCallbackForm(from: loginHTML, baseURL: loginPageURL) {
            return try await completePortalHandoff(
                callbackForm: callbackForm,
                instituteCode: trimmedCode,
                session: session,
                cookieJar: cookieJar
            )
        }

        // Detect active CAPTCHA widget or MFA page on login screen
        if Self.requiresInteractiveChallenge(html: loginHTML, url: loginPageURL) {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        guard let loginHost = loginPageURL.host?.lowercased(),
              loginHost == "idp.e-kreta.hu" || loginHost.hasSuffix(".e-kreta.hu") else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        guard let verificationToken = Self.extractAntiforgeryToken(in: loginHTML) else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        let returnUrl = Self.extractInputValue(named: "ReturnUrl", in: loginHTML)
            ?? Self.queryParameter(named: "ReturnUrl", from: loginPageURL)
            ?? ""
        let loginType = Self.extractInputValue(named: "loginType", in: loginHTML) ?? "InstituteLogin"
        let isTemporary = Self.extractInputValue(named: "IsTemporaryLogin", in: loginHTML) ?? "False"
        let clientId = Self.extractInputValue(named: "ClientId", in: loginHTML) ?? ""

        // Step 2: Best-effort whitespace pre-check mirroring browser flow
        if let checkURL = URL(string: "\(Self.idpOrigin)/account/checkpasswordforwhitespaces") {
            var checkReq = URLRequest(url: checkURL)
            checkReq.httpMethod = "POST"
            checkReq.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
            checkReq.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            checkReq.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            checkReq.setValue(Self.idpOrigin, forHTTPHeaderField: "Origin")
            checkReq.setValue(loginPageURL.absoluteString, forHTTPHeaderField: "Referer")
            let checkBody: [String: Any?] = [
                "password": password,
                "username": nil,
                "redirectUri": nil,
                "token": nil
            ]
            checkReq.httpBody = try? JSONSerialization.data(withJSONObject: checkBody.mapValues { $0 ?? NSNull() })
            _ = try? await performRequest(checkReq, session: session, cookieJar: cookieJar)
        }

        // Step 3: POST credentials to idp.e-kreta.hu/account/login (exact field names from KRÉTA dumps)
        let formActionRaw = Self.extractFormAction(in: loginHTML) ?? "/account/login"
        guard let postURL = URL(string: formActionRaw, relativeTo: loginPageURL)?.absoluteURL,
              let postHost = postURL.host?.lowercased(),
              postURL.scheme?.lowercased() == "https",
              postHost == "idp.e-kreta.hu" || postHost.hasSuffix(".e-kreta.hu") else {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        let formFields: [(String, String)] = [
            ("ReturnUrl", returnUrl),
            ("ClientId", clientId),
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
        loginPost.setValue(Self.idpOrigin, forHTTPHeaderField: "Origin")
        loginPost.setValue(loginPageURL.absoluteString, forHTTPHeaderField: "Referer")
        loginPost.httpBody = Self.formURLEncoded(formFields).data(using: .utf8)

        let (postData, postResponse) = try await performRequest(loginPost, session: session, cookieJar: cookieJar)

        // Follow any redirects returned by POST /account/login (e.g. -> /connect/authorize/callback or /account/loginwithtwofactor)
        let finalData: Data
        let finalResponse: HTTPURLResponse
        if (300...399).contains(postResponse.statusCode),
           let location = postResponse.value(forHTTPHeaderField: "Location"),
           let nextURL = URL(string: location, relativeTo: postResponse.url ?? postURL)?.absoluteURL {
            (finalData, finalResponse) = try await followRedirects(
                startingAt: nextURL,
                session: session,
                cookieJar: cookieJar,
                maxHops: 12
            )
        } else {
            finalData = postData
            finalResponse = postResponse
        }

        let finalURL = finalResponse.url ?? postURL
        let finalHTML = String(data: finalData, encoding: .utf8) ?? ""

        // Check for 2FA / interactive challenge after login POST
        if Self.requiresInteractiveChallenge(html: finalHTML, url: finalURL) {
            throw OIDCAuthError.requiresInteractiveWebLogin
        }

        // Step 4: Parse OIDC form_post (code, scope, state, session_state) and POST to school portal
        if let callbackForm = Self.parseOIDCCallbackForm(from: finalHTML, baseURL: finalURL) {
            return try await completePortalHandoff(
                callbackForm: callbackForm,
                instituteCode: trimmedCode,
                session: session,
                cookieJar: cookieJar
            )
        }

        // If still on /account/login (without twofactor) with login form -> invalid credentials
        let finalPath = finalURL.path.lowercased()
        if finalPath.contains("/account/login") && !finalPath.contains("twofactor") {
            throw OIDCAuthError.invalidCredentials
        }

        // Fallback: visit /Adminisztracio/BelepesKezelo in case IDP redirected directly to school
        if let belepesURL = URL(string: "https://\(trimmedCode).e-kreta.hu/Adminisztracio/BelepesKezelo") {
            let (bData, bResp) = try await followRedirects(
                startingAt: belepesURL,
                session: session,
                cookieJar: cookieJar,
                maxHops: 8
            )
            let bHTML = String(data: bData, encoding: .utf8) ?? ""
            if let callbackForm = Self.parseOIDCCallbackForm(from: bHTML, baseURL: bResp.url ?? belepesURL) {
                return try await completePortalHandoff(
                    callbackForm: callbackForm,
                    instituteCode: trimmedCode,
                    session: session,
                    cookieJar: cookieJar
                )
            }
        }

        return try await finalizePortalSession(instituteCode: trimmedCode, session: session, cookieJar: cookieJar)
    }

    // MARK: - Portal Handoff, Role Selection & Best-Effort BFF SSO

    private struct CallbackForm {
        let actionURL: URL
        let fields: [(String, String)]
    }

    private func completePortalHandoff(
        callbackForm: CallbackForm,
        instituteCode: String,
        session: URLSession,
        cookieJar: InMemoryCookieJar
    ) async throws -> OIDCAuthResult {
        var callbackPost = URLRequest(url: callbackForm.actionURL)
        callbackPost.httpMethod = "POST"
        callbackPost.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
        callbackPost.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        callbackPost.setValue(Self.idpOrigin, forHTTPHeaderField: "Origin")
        callbackPost.httpBody = Self.formURLEncoded(callbackForm.fields).data(using: .utf8)

        let (_, response) = try await performRequest(callbackPost, session: session, cookieJar: cookieJar)

        if (300...399).contains(response.statusCode),
           let loc = response.value(forHTTPHeaderField: "Location"),
           let next = URL(string: loc, relativeTo: response.url ?? callbackForm.actionURL)?.absoluteURL {
            _ = try? await followRedirects(
                startingAt: next,
                session: session,
                cookieJar: cookieJar,
                maxHops: 8
            )
        }

        return try await finalizePortalSession(instituteCode: instituteCode, session: session, cookieJar: cookieJar)
    }

    private func finalizePortalSession(
        instituteCode: String,
        session: URLSession,
        cookieJar: InMemoryCookieJar
    ) async throws -> OIDCAuthResult {
        let schoolOrigin = "https://\(instituteCode).e-kreta.hu"

        // Step 5: Switch to Ellenorzo role inside this cookie jar so the refreshed kreta.application cookie is captured!
        if let changeRoleURL = URL(string: "\(schoolOrigin)/Adminisztracio/SzerepkorValaszto/ChangeRole") {
            var roleReq = URLRequest(url: changeRoleURL)
            roleReq.httpMethod = "POST"
            roleReq.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
            roleReq.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            roleReq.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            roleReq.setValue(schoolOrigin, forHTTPHeaderField: "Origin")
            roleReq.setValue("\(schoolOrigin)/Adminisztracio/BelepesKezelo", forHTTPHeaderField: "Referer")
            roleReq.httpBody = #"{"Role":"Ellenorzo"}"#.data(using: .utf8)
            _ = try? await performRequest(roleReq, session: session, cookieJar: cookieJar)
        }

        // Step 6: Best-effort silent SSO for eÜgyintézés BFF inbox messages using the active idp.application cookie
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
        maxHops: Int,
        extraHeaders: [String: String] = [:]
    ) async throws -> (Data, HTTPURLResponse) {
        var currentURL = url
        for _ in 0..<maxHops {
            var req = URLRequest(url: currentURL)
            req.httpMethod = "GET"
            req.setValue(Self.browserUserAgent, forHTTPHeaderField: "User-Agent")
            req.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
            req.setValue("hu-HU,hu;q=0.9,en-US;q=0.8,en;q=0.7", forHTTPHeaderField: "Accept-Language")
            for (k, v) in extraHeaders {
                req.setValue(v, forHTTPHeaderField: k)
            }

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
        if lowerPath.contains("loginwithtwofactor")
            || lowerPath.contains("twofactor")
            || lowerPath.contains("changepassword") {
            return true
        }
        let lowerHTML = html.lowercased()
        // Specific active CAPTCHA / 2FA widget markers (avoid bare substring false positives)
        let challengeMarkers = [
            "class=\"g-recaptcha\"",
            "class='g-recaptcha'",
            "class=\"h-captcha\"",
            "class='h-captcha'",
            "class=\"cf-turnstile\"",
            "class='cf-turnstile'",
            "name=\"verificationvalue\"",
            "name='verificationvalue'",
            "class=\"otp-input\"",
            "name=\"verificationtype\""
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

        // Collect all <input> fields inside the callback form (preserving code, scope, state, session_state, etc.)
        var fields: [(String, String)] = []
        var seen = Set<String>()
        let inputPatterns = [
            #"<input\b[^>]*\bname\s*=\s*["']([^"']+)["'][^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*>"#,
            #"<input\b[^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*\bname\s*=\s*["']([^"']+)["'][^>]*>"#
        ]
        let nsRange = NSRange(html.startIndex..., in: html)
        for (idx, pattern) in inputPatterns.enumerated() {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: html, range: nsRange) {
                guard match.numberOfRanges >= 3,
                      let r1 = Range(match.range(at: 1), in: html),
                      let r2 = Range(match.range(at: 2), in: html) else { continue }
                let name = idx == 0 ? String(html[r1]) : String(html[r2])
                let rawVal = idx == 0 ? String(html[r2]) : String(html[r1])
                if !seen.contains(name) {
                    seen.insert(name)
                    fields.append((name, HTMLUtilities.decodeEntities(rawVal)))
                }
            }
        }
        if !seen.contains("code") {
            fields.insert(("code", code), at: 0)
        }
        return CallbackForm(actionURL: actionURL, fields: fields)
    }

    static func extractAntiforgeryToken(in html: String) -> String? {
        if let standard = extractInputValue(named: "__RequestVerificationToken", in: html), !standard.isEmpty {
            return standard
        }
        // Fallback for ASP.NET CfDJ... antiforgery tokens near RequestVerificationToken
        let fallbackPatterns = [
            #"RequestVerificationToken.{0,120}?(CfDJ[A-Za-z0-9_-]{20,})"#,
            #"(CfDJ[A-Za-z0-9_-]{30,}).{0,120}?RequestVerificationToken"#
        ]
        let nsRange = NSRange(html.startIndex..., in: html)
        for pattern in fallbackPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
               let match = regex.firstMatch(in: html, range: nsRange),
               match.numberOfRanges >= 2,
               let range = Range(match.range(at: 1), in: html) {
                return String(html[range])
            }
        }
        return nil
    }

    static func extractInputValue(named name: String, in html: String) -> String? {
        let escapedName = NSRegularExpression.escapedPattern(for: name)
        let patterns = [
            #"<input\b[^>]*\bname\s*=\s*["']\#(escapedName)["'][^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*>"#,
            #"<input\b[^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*\bname\s*=\s*["']\#(escapedName)["'][^>]*>"#,
            #"<input\b[^>]*\bid\s*=\s*["']\#(escapedName)["'][^>]*\bvalue\s*=\s*["']([^"']*)["'][^>]*>"#
        ]
        let nsRange = NSRange(html.startIndex..., in: html)
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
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
