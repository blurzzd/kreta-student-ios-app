import Combine
import Foundation

/// Partially verified homework item (`GET /api/TanuloHaziFeladatApi/GetTanulotHaziFeladatGrid`).
public struct HomeworkItem: Codable, Identifiable, Equatable, Sendable {
    public let subjectId: Int?
    public let eventId: Int?
    public let subjectName: String
    public let teacherName: String?
    public let text: String
    public let assignedDateRaw: String?
    public let deadlineRaw: String?

    public var id: String {
        "\(eventId ?? 0)-\(subjectId ?? 0)-\(deadlineRaw ?? "")-\(text.prefix(24))"
    }

    enum CodingKeys: String, CodingKey {
        case subjectId = "TantargyId"
        case eventId = "EventId"
        case subjectName = "TantargyNev"
        case teacherName = "TanarNeve"
        case text = "HaziFeladatSzoveg"
        case assignedDateRaw = "HaziFeladatTenylegesRogzitesDatuma"
        case deadlineRaw = "HaziFeladatHatarido"
    }

    public init(
        subjectId: Int? = nil,
        eventId: Int? = nil,
        subjectName: String,
        teacherName: String? = nil,
        text: String,
        assignedDateRaw: String? = nil,
        deadlineRaw: String? = nil
    ) {
        self.subjectId = subjectId
        self.eventId = eventId
        self.subjectName = subjectName
        self.teacherName = teacherName
        self.text = text
        self.assignedDateRaw = assignedDateRaw
        self.deadlineRaw = deadlineRaw
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.subjectId = try? c.decodeIfPresent(Int.self, forKey: .subjectId)
        self.eventId = try? c.decodeIfPresent(Int.self, forKey: .eventId)
        self.subjectName = (try? c.decodeIfPresent(String.self, forKey: .subjectName)) ?? "—"
        self.teacherName = try? c.decodeIfPresent(String.self, forKey: .teacherName)
        let rawText = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        self.text = HTMLUtilities.stripHTML(rawText)
        self.assignedDateRaw = try? c.decodeIfPresent(String.self, forKey: .assignedDateRaw)
        self.deadlineRaw = try? c.decodeIfPresent(String.self, forKey: .deadlineRaw)
    }

    public var deadline: Date? { KretaDateParser.parse(deadlineRaw) }
    public var assignedDate: Date? { KretaDateParser.parse(assignedDateRaw) }

    public func isOverdue(at now: Date = Date()) -> Bool {
        guard let d = deadline else { return false }
        return d < now
    }
}

/// Verified announced exam (`GET /api/TanuloBejelentettSzamonkeresekApi/GetBejelentettSzamonkeresekGrid`).
/// Note: API returns `ID` as a JSON String.
public struct AnnouncedExam: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let examDateRaw: String
    public let weekdayName: String?
    public let periodNumber: Int?
    public let teacherName: String?
    public let subjectName: String
    public let classGroupName: String?
    public let modeName: String?
    public let title: String?
    public let announcedDateRaw: String?

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case examDateRaw = "SzamonkeresDatuma"
        case weekdayName = "HetNapjaNev"
        case periodNumber = "Oraszam"
        case teacherName = "TanarNev"
        case subjectName = "TargyNev"
        case classGroupName = "OsztalyNev"
        case modeName = "ErtekelesModNev"
        case title = "SzamonkeresMegnevezes"
        case announcedDateRaw = "BejelentesDatuma"
    }

    public init(
        id: String,
        examDateRaw: String,
        weekdayName: String? = nil,
        periodNumber: Int? = nil,
        teacherName: String? = nil,
        subjectName: String,
        classGroupName: String? = nil,
        modeName: String? = nil,
        title: String? = nil,
        announcedDateRaw: String? = nil
    ) {
        self.id = id
        self.examDateRaw = examDateRaw
        self.weekdayName = weekdayName
        self.periodNumber = periodNumber
        self.teacherName = teacherName
        self.subjectName = subjectName
        self.classGroupName = classGroupName
        self.modeName = modeName
        self.title = title
        self.announcedDateRaw = announcedDateRaw
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let strId = try? c.decodeIfPresent(String.self, forKey: .id) {
            self.id = strId
        } else if let intId = try? c.decodeIfPresent(Int.self, forKey: .id) {
            self.id = String(intId)
        } else {
            self.id = UUID().uuidString
        }
        self.examDateRaw = (try? c.decodeIfPresent(String.self, forKey: .examDateRaw)) ?? ""
        self.weekdayName = try? c.decodeIfPresent(String.self, forKey: .weekdayName)
        self.periodNumber = try? c.decodeIfPresent(Int.self, forKey: .periodNumber)
        self.teacherName = try? c.decodeIfPresent(String.self, forKey: .teacherName)
        self.subjectName = (try? c.decodeIfPresent(String.self, forKey: .subjectName)) ?? "—"
        self.classGroupName = try? c.decodeIfPresent(String.self, forKey: .classGroupName)
        self.modeName = try? c.decodeIfPresent(String.self, forKey: .modeName)
        self.title = try? c.decodeIfPresent(String.self, forKey: .title)
        self.announcedDateRaw = try? c.decodeIfPresent(String.self, forKey: .announcedDateRaw)
    }

    public var examDate: Date? { KretaDateParser.parse(examDateRaw) }
}

/// On-device persistence for student homework completion checkmarks (since KRÉTA web portal has no write API for this).
@MainActor
public final class LocalHomeworkStore: ObservableObject {
    @Published public private(set) var completedIDs: Set<String>
    private let defaults: UserDefaults
    private let storageKey = "hu.kretastudent.homework.completedIDs"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved = defaults.stringArray(forKey: storageKey) ?? []
        self.completedIDs = Set(saved)
    }

    public func isCompleted(_ item: HomeworkItem) -> Bool {
        completedIDs.contains(item.id)
    }

    public func toggle(_ item: HomeworkItem) {
        if completedIDs.contains(item.id) {
            completedIDs.remove(item.id)
        } else {
            completedIDs.insert(item.id)
        }
        defaults.set(Array(completedIDs), forKey: storageKey)
    }
}
