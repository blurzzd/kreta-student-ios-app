import Foundation

/// Centralized async/await URLSession client for KRÉTA Web Portal & eÜgyintézés BFF.
/// - Handles required headers (`X-Requested-With`, `X-CSRF: 1`, `Referer`)
/// - Detects expired sessions (401 or redirect to idp.e-kreta.hu)
/// - Bounded retry on transient GET errors
/// - Never logs cookies or credentials
public final class KretaAPIClient: @unchecked Sendable {
    private let session: URLSession
    private let cache: ResponseCache
    private let directoryBaseURL: URL
    private let bffBaseURL: URL

    public init(
        session: URLSession = .shared,
        cache: ResponseCache = ResponseCache(),
        directoryBaseURL: URL = URL(string: "https://intezmenykereso.e-kreta.hu")!,
        bffBaseURL: URL = URL(string: "https://eugyintezes.e-kreta.hu")!
    ) {
        self.session = session
        self.cache = cache
        self.directoryBaseURL = directoryBaseURL
        self.bffBaseURL = bffBaseURL
    }

    public func buildRequest(for endpoint: KretaEndpoint, studentSession: StudentSession?) throws -> URLRequest {
        let baseURL: URL
        switch endpoint.hostKind {
        case .directory:
            baseURL = directoryBaseURL
        case .bff:
            baseURL = bffBaseURL
        case .portal:
            guard let portalURL = studentSession?.portalBaseURL else {
                throw KretaError.sessionExpired
            }
            baseURL = portalURL
        }

        guard var components = URLComponents(url: baseURL.appendingPathComponent(endpoint.path), resolvingAgainstBaseURL: false) else {
            throw KretaError.invalidURL
        }
        if !endpoint.queryItems.isEmpty {
            components.queryItems = endpoint.queryItems
        }
        guard let url = components.url else {
            throw KretaError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = endpoint.method.rawValue
        request.timeoutInterval = 20
        request.httpShouldHandleCookies = false // Explicitly controlled from Keychain session

        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile", forHTTPHeaderField: "User-Agent")

        if endpoint.isAjax {
            request.setValue("application/json, text/javascript, */*; q=0.01", forHTTPHeaderField: "Accept")
        } else {
            request.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
        }

        switch endpoint.hostKind {
        case .portal:
            if endpoint.isAjax {
                request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
            }
            if let ref = endpoint.refererPath {
                request.setValue(baseURL.appendingPathComponent(ref).absoluteString, forHTTPHeaderField: "Referer")
            }
            if endpoint.method == .post {
                request.setValue(baseURL.absoluteString, forHTTPHeaderField: "Origin")
            }
            if let cookie = studentSession?.portalCookieHeader {
                request.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
        case .bff:
            request.setValue("1", forHTTPHeaderField: "X-CSRF")
            request.setValue(bffBaseURL.absoluteString, forHTTPHeaderField: "Referer")
            if endpoint.method == .post {
                request.setValue(bffBaseURL.absoluteString, forHTTPHeaderField: "Origin")
            }
            if let cookie = studentSession?.bffCookieHeader {
                request.setValue(cookie, forHTTPHeaderField: "Cookie")
            }
        case .directory:
            break
        }

        if let body = endpoint.jsonBody {
            request.httpBody = body
            request.setValue("application/json; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }

        return request
    }

    public func fetchData(
        _ endpoint: KretaEndpoint,
        studentSession: StudentSession?,
        cacheTTL: TimeInterval? = nil
    ) async throws -> Data {
        let request = try buildRequest(for: endpoint, studentSession: studentSession)
        let cacheKey = "\(endpoint.method.rawValue):\(request.url?.absoluteString ?? "")"

        if let ttl = cacheTTL, endpoint.method == .get,
           let cached = await cache.get(key: cacheKey, maxAge: ttl) {
            return cached
        }

        let maxAttempts = (endpoint.method == .get) ? 3 : 1
        var lastError: Error = KretaError.networkFailure("Unknown")

        for attempt in 1...maxAttempts {
            try Task.checkCancellation()
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw KretaError.networkFailure("Non-HTTP response")
                }

                // Detect IDP login redirect as expired session
                if let finalHost = http.url?.host?.lowercased(), finalHost.contains("idp.e-kreta.hu") {
                    throw KretaError.sessionExpired
                }
                if http.statusCode == 401 || http.statusCode == 403 {
                    throw KretaError.sessionExpired
                }
                if (500...599).contains(http.statusCode), attempt < maxAttempts {
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 400_000_000)
                    continue
                }
                guard (200...299).contains(http.statusCode) else {
                    throw KretaError.httpStatus(http.statusCode)
                }

                // If we expected JSON AJAX response but got HTML login page, session expired
                if endpoint.isAjax,
                   let ct = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
                   ct.contains("text/html"),
                   endpoint.path != "/Layout/GetRemainingTime" {
                    throw KretaError.sessionExpired
                }

                if cacheTTL != nil, endpoint.method == .get {
                    await cache.set(data, forKey: cacheKey)
                }
                return data
            } catch let error as KretaError {
                throw error
            } catch is CancellationError {
                throw KretaError.cancelled
            } catch let urlError as URLError where urlError.code == .cancelled {
                throw KretaError.cancelled
            } catch {
                lastError = error
                if attempt < maxAttempts {
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 400_000_000)
                }
            }
        }

        throw KretaError.networkFailure(lastError.localizedDescription)
    }

    public func fetchJSON<T: Decodable>(
        _ endpoint: KretaEndpoint,
        as type: T.Type,
        studentSession: StudentSession?,
        cacheTTL: TimeInterval? = nil
    ) async throws -> T {
        let data = try await fetchData(endpoint, studentSession: studentSession, cacheTTL: cacheTTL)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw KretaError.decodingFailure(error.localizedDescription)
        }
    }

    public func fetchKendoGrid<Item: Decodable & Sendable>(
        _ endpoint: KretaEndpoint,
        itemType: Item.Type,
        studentSession: StudentSession?,
        cacheTTL: TimeInterval? = nil
    ) async throws -> [Item] {
        let envelope = try await fetchJSON(endpoint, as: KendoGridResponse<Item>.self, studentSession: studentSession, cacheTTL: cacheTTL)
        if let err = envelope.errors, !err.isEmpty {
            throw KretaError.kendoError(err)
        }
        return envelope.data
    }

    public func clearCache() async {
        await cache.clearAll()
    }
}
