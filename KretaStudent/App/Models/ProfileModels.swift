import Foundation

/// Verified response from `POST /Layout/GetLayoutInformation`.
public struct LayoutInformation: Codable, Equatable, Sendable {
    public let organizationName: String
    public let homePageUrl: String?
    public let userMenu: UserMenuInfo?

    enum CodingKeys: String, CodingKey {
        case organizationName = "OrganizationName"
        case homePageUrl = "HomePageUrl"
        case userMenu = "UserMenu"
    }

    public init(organizationName: String, homePageUrl: String? = nil, userMenu: UserMenuInfo? = nil) {
        self.organizationName = organizationName
        self.homePageUrl = homePageUrl
        self.userMenu = userMenu
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.organizationName = (try? c.decodeIfPresent(String.self, forKey: .organizationName)) ?? ""
        self.homePageUrl = try? c.decodeIfPresent(String.self, forKey: .homePageUrl)
        self.userMenu = try? c.decodeIfPresent(UserMenuInfo.self, forKey: .userMenu)
    }
}

public struct UserMenuInfo: Codable, Equatable, Sendable {
    public let userName: String?
    public let messageCount: String?
    public let eventCount: String?

    enum CodingKeys: String, CodingKey {
        case userName = "UserName"
        case messageCount = "MessageCount"
        case eventCount = "EventCount"
    }

    public init(userName: String?, messageCount: String? = nil, eventCount: String? = nil) {
        self.userName = userName
        self.messageCount = messageCount
        self.eventCount = eventCount
    }
}

/// Verified response item from `GET /api/IntezmenyApi/GetIntezmenyMukodesiHelyGrid`.
public struct InstitutionLocation: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let name: String
    public let postalCode: String?
    public let city: String?
    public let phone: String?
    public let email: String?
    public let isHeadquarters: Bool

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case name = "Nev"
        case postalCode = "Iranyitoszam"
        case city = "Varos"
        case phone = "Telefon"
        case email = "Email"
        case isHeadquarters = "Szekhely_BOOL"
    }

    public init(
        id: Int,
        name: String,
        postalCode: String? = nil,
        city: String? = nil,
        phone: String? = nil,
        email: String? = nil,
        isHeadquarters: Bool = true
    ) {
        self.id = id
        self.name = name
        self.postalCode = postalCode
        self.city = city
        self.phone = phone
        self.email = email
        self.isHeadquarters = isHeadquarters
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? 0
        self.name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        self.postalCode = try? c.decodeIfPresent(String.self, forKey: .postalCode)
        self.city = try? c.decodeIfPresent(String.self, forKey: .city)
        self.phone = try? c.decodeIfPresent(String.self, forKey: .phone)
        self.email = try? c.decodeIfPresent(String.self, forKey: .email)
        self.isHeadquarters = (try? c.decodeIfPresent(Bool.self, forKey: .isHeadquarters)) ?? false
    }
}

public struct StudentProfile: Codable, Equatable, Sendable {
    public let displayName: String
    public let institutionName: String
    public let instituteCode: String
    public let city: String?
    public let email: String?
    public let phone: String?
    public let unreadMessageCount: Int
    public let sessionRemainingSeconds: Int?
    public let isDemoMode: Bool

    public init(
        displayName: String,
        institutionName: String,
        instituteCode: String,
        city: String? = nil,
        email: String? = nil,
        phone: String? = nil,
        unreadMessageCount: Int = 0,
        sessionRemainingSeconds: Int? = nil,
        isDemoMode: Bool = false
    ) {
        self.displayName = displayName
        self.institutionName = institutionName
        self.instituteCode = instituteCode
        self.city = city
        self.email = email
        self.phone = phone
        self.unreadMessageCount = unreadMessageCount
        self.sessionRemainingSeconds = sessionRemainingSeconds
        self.isDemoMode = isDemoMode
    }

    /// Strips the ephemeral live session countdown when serving a cached snapshot across app restarts.
    public func withoutLiveSessionTimer() -> StudentProfile {
        StudentProfile(
            displayName: displayName,
            institutionName: institutionName,
            instituteCode: instituteCode,
            city: city,
            email: email,
            phone: phone,
            unreadMessageCount: unreadMessageCount,
            sessionRemainingSeconds: nil,
            isDemoMode: isDemoMode
        )
    }
}

public struct MaintenanceWarning: Codable, Equatable, Sendable {
    public let isMaintenance: Bool
    public let durationMinutes: Int

    enum CodingKeys: String, CodingKey {
        case isMaintenance = "isFrissites"
        case durationMinutes = "duration"
    }

    public init(isMaintenance: Bool = false, durationMinutes: Int = 0) {
        self.isMaintenance = isMaintenance
        self.durationMinutes = durationMinutes
    }
}

public struct UnreadMessagesCount: Codable, Equatable, Sendable {
    public let count: Int
    public let frequencyRateMs: Int

    enum CodingKeys: String, CodingKey {
        case count = "cnt"
        case frequencyRateMs = "frequencyRate"
    }
}
