import Foundation

/// Verified attendance / absence / delay item (`GET /api/HianyzasokApi/GetHianyzasGrid`).
public struct AbsenceItem: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let absenceDateRaw: String
    public let recordedDateRaw: String?
    public let lessonStartRaw: String?
    public let lessonEndRaw: String?
    public let periodNumber: Int?
    public let subjectName: String?
    public let topic: String?
    public let teacherName: String?
    public let typeName: String
    public let delayMinutes: Int?
    public let isExcused: Bool
    public let excuseTypeName: String?
    public let comment: String?

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case absenceDateRaw = "MulasztasDatum"
        case recordedDateRaw = "RogzitesDatum"
        case lessonStartRaw = "TanitasiOraKezdete"
        case lessonEndRaw = "TanitasiOraVege"
        case periodNumber = "Oraszam"
        case subjectName = "Targy"
        case topic = "Tema"
        case teacherName = "TanarNeve"
        case typeName = "MulasztasTipus_DNAME"
        case delayMinutes = "Perc"
        case isExcused = "Igazolt_BOOL"
        case excuseTypeName = "IgazolasTipus_DNAME"
        case comment = "Megjegyzes"
    }

    public init(
        id: Int,
        absenceDateRaw: String,
        recordedDateRaw: String? = nil,
        lessonStartRaw: String? = nil,
        lessonEndRaw: String? = nil,
        periodNumber: Int? = nil,
        subjectName: String? = nil,
        topic: String? = nil,
        teacherName: String? = nil,
        typeName: String = "Hiányzás",
        delayMinutes: Int? = nil,
        isExcused: Bool = false,
        excuseTypeName: String? = nil,
        comment: String? = nil
    ) {
        self.id = id
        self.absenceDateRaw = absenceDateRaw
        self.recordedDateRaw = recordedDateRaw
        self.lessonStartRaw = lessonStartRaw
        self.lessonEndRaw = lessonEndRaw
        self.periodNumber = periodNumber
        self.subjectName = subjectName
        self.topic = topic
        self.teacherName = teacherName
        self.typeName = typeName
        self.delayMinutes = delayMinutes
        self.isExcused = isExcused
        self.excuseTypeName = excuseTypeName
        self.comment = comment
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? Int.random(in: 1...999_999)
        self.absenceDateRaw = (try? c.decodeIfPresent(String.self, forKey: .absenceDateRaw)) ?? ""
        self.recordedDateRaw = try? c.decodeIfPresent(String.self, forKey: .recordedDateRaw)
        self.lessonStartRaw = try? c.decodeIfPresent(String.self, forKey: .lessonStartRaw)
        self.lessonEndRaw = try? c.decodeIfPresent(String.self, forKey: .lessonEndRaw)
        self.periodNumber = try? c.decodeIfPresent(Int.self, forKey: .periodNumber)
        self.subjectName = try? c.decodeIfPresent(String.self, forKey: .subjectName)
        self.topic = try? c.decodeIfPresent(String.self, forKey: .topic)
        self.teacherName = try? c.decodeIfPresent(String.self, forKey: .teacherName)
        self.typeName = (try? c.decodeIfPresent(String.self, forKey: .typeName)) ?? "Hiányzás"
        self.delayMinutes = try? c.decodeIfPresent(Int.self, forKey: .delayMinutes)
        self.isExcused = (try? c.decodeIfPresent(Bool.self, forKey: .isExcused)) ?? false
        self.excuseTypeName = try? c.decodeIfPresent(String.self, forKey: .excuseTypeName)
        self.comment = try? c.decodeIfPresent(String.self, forKey: .comment)
    }

    public var date: Date? { KretaDateParser.parse(absenceDateRaw) }
    public var isDelay: Bool { (delayMinutes ?? 0) > 0 || typeName.lowercased().contains("késés") }
}

public struct AttendanceSummary: Equatable, Sendable {
    public let excusedAbsences: Int
    public let unexcusedAbsences: Int
    public let totalDelayMinutes: Int
    public let delayCount: Int

    public init(items: [AbsenceItem]) {
        let fullAbsences = items.filter { !$0.isDelay }
        let delays = items.filter { $0.isDelay }
        self.excusedAbsences = fullAbsences.filter { $0.isExcused }.count
        self.unexcusedAbsences = fullAbsences.filter { !$0.isExcused }.count
        self.delayCount = delays.count
        self.totalDelayMinutes = delays.compactMap { $0.delayMinutes }.reduce(0, +)
    }
}
