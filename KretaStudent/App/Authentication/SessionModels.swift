import Foundation

public struct InstituteItem: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let code: String
    public let displayName: String

    public var id: String { code }

    public init(code: String, displayName: String) {
        self.code = code
        self.displayName = displayName
    }
}

public struct StoredCookie: Codable, Equatable, Sendable {
    public let name: String
    public let value: String
    public let domain: String
    public let path: String

    public init(name: String, value: String, domain: String, path: String = "/") {
        self.name = name
        self.value = value
        self.domain = domain
        self.path = path
    }
}

public struct StudentSession: Codable, Equatable, Sendable {
    public let instituteCode: String
    public let instituteName: String
    public let portalCookies: [StoredCookie]
    public let bffCookies: [StoredCookie]
    public let isDemo: Bool
    public let createdAt: Date

    public init(
        instituteCode: String,
        instituteName: String,
        portalCookies: [StoredCookie] = [],
        bffCookies: [StoredCookie] = [],
        isDemo: Bool = false,
        createdAt: Date = Date()
    ) {
        self.instituteCode = instituteCode
        self.instituteName = instituteName
        self.portalCookies = portalCookies
        self.bffCookies = bffCookies
        self.isDemo = isDemo
        self.createdAt = createdAt
    }

    public var portalBaseURL: URL {
        URL(string: "https://\(instituteCode).e-kreta.hu")!
    }

    public var portalCookieHeader: String? {
        guard !portalCookies.isEmpty else { return nil }
        return portalCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }

    public var bffCookieHeader: String? {
        guard !bffCookies.isEmpty else { return nil }
        return bffCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
    }
}
