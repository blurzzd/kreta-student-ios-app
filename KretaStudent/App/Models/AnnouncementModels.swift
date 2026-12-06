import Foundation

/// Verified teacher note/remark (`GET /api/FeljegyzesekApi/GetInformaciokFeljegyzesekGrid`).
public struct TeacherNote: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let dateRaw: String
    public let typeName: String
    public let teacherName: String?
    public let title: String?
    public let content: String?
    public let contentHTML: String?
    public let comment: String?

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case dateRaw = "Datum"
        case typeName = "Tipus_DNAME"
        case teacherName = "Tanar"
        case title = "Cim"
        case content = "Tartalom"
        case contentHTML = "TartalomWeb"
        case comment = "Megjegyzes"
    }

    public init(
        id: Int,
        dateRaw: String,
        typeName: String,
        teacherName: String? = nil,
        title: String? = nil,
        content: String? = nil,
        contentHTML: String? = nil,
        comment: String? = nil
    ) {
        self.id = id
        self.dateRaw = dateRaw
        self.typeName = typeName
        self.teacherName = teacherName
        self.title = title
        self.content = content
        self.contentHTML = contentHTML
        self.comment = comment
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? Int.random(in: 1...999_999)
        self.dateRaw = (try? c.decodeIfPresent(String.self, forKey: .dateRaw)) ?? ""
        self.typeName = (try? c.decodeIfPresent(String.self, forKey: .typeName)) ?? ""
        self.teacherName = try? c.decodeIfPresent(String.self, forKey: .teacherName)
        self.title = try? c.decodeIfPresent(String.self, forKey: .title)
        self.content = try? c.decodeIfPresent(String.self, forKey: .content)
        self.contentHTML = try? c.decodeIfPresent(String.self, forKey: .contentHTML)
        self.comment = try? c.decodeIfPresent(String.self, forKey: .comment)
    }

    public var date: Date? { KretaDateParser.parse(dateRaw) }

    public var cleanBody: String {
        if let content = content?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty {
            return content
        }
        return HTMLUtilities.stripHTML(contentHTML)
    }
}

/// Partially verified noticeboard response (`GET /Intezmeny/Faliujsag/GetMoreEntries`).
public struct NoticeboardResponse: Codable, Sendable {
    public let items: [NoticeboardEntry]
    public let itemCount: Int

    enum CodingKeys: String, CodingKey {
        case items = "FaliujsagElemek"
        case itemCount = "ItemCount"
    }

    public init(items: [NoticeboardEntry] = [], itemCount: Int = 0) {
        self.items = items
        self.itemCount = itemCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.items = (try? c.decodeIfPresent([NoticeboardEntry].self, forKey: .items)) ?? []
        self.itemCount = (try? c.decodeIfPresent(Int.self, forKey: .itemCount)) ?? self.items.count
    }
}

public struct NoticeboardEntry: Codable, Identifiable, Equatable, Sendable {
    public let year: String?
    public let month: String?
    public let day: String?
    public let title: String
    public let authorName: String?

    public var id: String { "\(year ?? "")-\(month ?? "")-\(day ?? "")-\(title)" }

    enum CodingKeys: String, CodingKey {
        case year = "DatumEv"
        case month = "DatumHonap"
        case day = "DatumNap"
        case title = "EsemenyCime"
        case authorName = "Nev"
    }

    public init(year: String? = nil, month: String? = nil, day: String? = nil, title: String, authorName: String? = nil) {
        self.year = year
        self.month = month
        self.day = day
        self.title = title
        self.authorName = authorName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.year = try? c.decodeIfPresent(String.self, forKey: .year)
        self.month = try? c.decodeIfPresent(String.self, forKey: .month)
        self.day = try? c.decodeIfPresent(String.self, forKey: .day)
        self.title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        self.authorName = try? c.decodeIfPresent(String.self, forKey: .authorName)
    }
}

/// Verified eÜgyintézés BFF inbox list (`POST eugyintezes.e-kreta.hu/api/v1/uzenet/postaladaelemek/beerkezett`).
public struct InboxPageResponse: Codable, Sendable {
    public let items: [InboxMessage]
    public let pageNumber: Int
    public let pageSize: Int
    public let totalPages: Int
    public let totalCount: Int

    public init(items: [InboxMessage] = [], pageNumber: Int = 1, pageSize: Int = 20, totalPages: Int = 1, totalCount: Int = 0) {
        self.items = items
        self.pageNumber = pageNumber
        self.pageSize = pageSize
        self.totalPages = totalPages
        self.totalCount = totalCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.items = (try? c.decodeIfPresent([InboxMessage].self, forKey: .items)) ?? []
        self.pageNumber = (try? c.decodeIfPresent(Int.self, forKey: .pageNumber)) ?? 1
        self.pageSize = (try? c.decodeIfPresent(Int.self, forKey: .pageSize)) ?? 20
        self.totalPages = (try? c.decodeIfPresent(Int.self, forKey: .totalPages)) ?? 1
        self.totalCount = (try? c.decodeIfPresent(Int.self, forKey: .totalCount)) ?? self.items.count
    }
}

public struct InboxMessage: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let messageId: Int
    public let sentDateRaw: String
    public let senderName: String
    public let senderTitle: String?
    public let subject: String
    public let hasAttachment: Bool
    public let isRead: Bool

    enum CodingKeys: String, CodingKey {
        case id = "azonosito"
        case messageId = "uzenetAzonosito"
        case sentDateRaw = "uzenetKuldesDatum"
        case senderName = "uzenetFeladoNev"
        case senderTitle = "uzenetFeladoTitulus"
        case subject = "uzenetTargy"
        case hasAttachment = "hasCsatolmany"
        case isRead = "isElolvasva"
    }

    public init(
        id: Int,
        messageId: Int,
        sentDateRaw: String,
        senderName: String,
        senderTitle: String? = nil,
        subject: String,
        hasAttachment: Bool = false,
        isRead: Bool = false
    ) {
        self.id = id
        self.messageId = messageId
        self.sentDateRaw = sentDateRaw
        self.senderName = senderName
        self.senderTitle = senderTitle
        self.subject = subject
        self.hasAttachment = hasAttachment
        self.isRead = isRead
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? Int.random(in: 1...999_999)
        self.messageId = (try? c.decodeIfPresent(Int.self, forKey: .messageId)) ?? 0
        self.sentDateRaw = (try? c.decodeIfPresent(String.self, forKey: .sentDateRaw)) ?? ""
        self.senderName = (try? c.decodeIfPresent(String.self, forKey: .senderName)) ?? "—"
        self.senderTitle = try? c.decodeIfPresent(String.self, forKey: .senderTitle)
        self.subject = (try? c.decodeIfPresent(String.self, forKey: .subject)) ?? "—"
        self.hasAttachment = (try? c.decodeIfPresent(Bool.self, forKey: .hasAttachment)) ?? false
        self.isRead = (try? c.decodeIfPresent(Bool.self, forKey: .isRead)) ?? false
    }

    public var sentDate: Date? { KretaDateParser.parse(sentDateRaw) }
}
