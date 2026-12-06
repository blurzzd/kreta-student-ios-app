import Foundation

/// Verified response item from `GET /api/CalendarApi/GetTanevHetek`.
public struct SchoolWeek: Codable, Identifiable, Equatable, Sendable {
    public let value: String
    public let text: String
    public let groupName: String?
    public let isSelected: Bool

    public var id: String { value }

    public var startDate: Date? {
        KretaDateParser.parse(value)
    }

    enum CodingKeys: String, CodingKey {
        case value = "Value"
        case text = "Text"
        case groupName = "GroupName"
        case isSelected = "IsSelected"
    }

    public init(value: String, text: String, groupName: String? = nil, isSelected: Bool = false) {
        self.value = value
        self.text = text
        self.groupName = groupName
        self.isSelected = isSelected
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.value = (try? c.decodeIfPresent(String.self, forKey: .value)) ?? ""
        self.text = (try? c.decodeIfPresent(String.self, forKey: .text)) ?? ""
        self.groupName = try? c.decodeIfPresent(String.self, forKey: .groupName)
        self.isSelected = (try? c.decodeIfPresent(Bool.self, forKey: .isSelected)) ?? false
    }
}

/// Lesson lifecycle state derived from verified `oraType` and `isElmaradt` flags.
public enum LessonState: String, Equatable, Sendable {
    case scheduled   // oraType == 1
    case held        // oraType == 2
    case cancelled   // oraType == 6 or isElmaradt == true
}

/// Verified response item from `GET /api/CalendarApi/GetTanuloOrarend`.
public struct TimetableLesson: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let datumRaw: String
    public let startRaw: String
    public let endRaw: String
    public let periodNumber: Int?
    public let periodLabel: String?
    public let oraType: Int
    public let subject: String?
    public let subjectCategory: String?
    public let topic: String?
    public let title: String?
    public let recurrence: String?
    public let isCancelled: Bool
    public let isDeleted: Bool
    public let substitutionId: Int?
    public let hasHomework: Bool
    public let isHomeworkDone: Bool
    public let isHomeworkOverdue: Bool
    public let hasAnnouncedExam: Bool
    public let isOnline: Bool
    public let colorHex: String?
    public let tooltipHTML: String?

    enum CodingKeys: String, CodingKey {
        case id
        case datumRaw = "datum"
        case startRaw = "start"
        case endRaw = "end"
        case periodNumber = "hanyadikora"
        case periodLabel = "oraszam"
        case oraType
        case subject = "Tantargy"
        case subjectCategory = "TantargyKategoria"
        case topic = "Tema"
        case title
        case recurrence = "hetirend"
        case isCancelled = "isElmaradt"
        case isDeleted = "Torolt"
        case substitutionId = "helyettesitesId"
        case hasHomework = "hasHaziFeladat"
        case isHomeworkDone = "IsHaziFeladatKesz"
        case isHomeworkOverdue = "IsHaziFeladatLejart"
        case hasAnnouncedExam = "hasBejelentettSzamonkeres"
        case isOnline = "OnlineOra"
        case colorHex = "color"
        case tooltipHTML = "TooltipMsg"
    }

    public init(
        id: Int,
        datumRaw: String,
        startRaw: String,
        endRaw: String,
        periodNumber: Int? = nil,
        periodLabel: String? = nil,
        oraType: Int = 1,
        subject: String? = nil,
        subjectCategory: String? = nil,
        topic: String? = nil,
        title: String? = nil,
        recurrence: String? = nil,
        isCancelled: Bool = false,
        isDeleted: Bool = false,
        substitutionId: Int? = nil,
        hasHomework: Bool = false,
        isHomeworkDone: Bool = false,
        isHomeworkOverdue: Bool = false,
        hasAnnouncedExam: Bool = false,
        isOnline: Bool = false,
        colorHex: String? = nil,
        tooltipHTML: String? = nil
    ) {
        self.id = id
        self.datumRaw = datumRaw
        self.startRaw = startRaw
        self.endRaw = endRaw
        self.periodNumber = periodNumber
        self.periodLabel = periodLabel
        self.oraType = oraType
        self.subject = subject
        self.subjectCategory = subjectCategory
        self.topic = topic
        self.title = title
        self.recurrence = recurrence
        self.isCancelled = isCancelled
        self.isDeleted = isDeleted
        self.substitutionId = substitutionId
        self.hasHomework = hasHomework
        self.isHomeworkDone = isHomeworkDone
        self.isHomeworkOverdue = isHomeworkOverdue
        self.hasAnnouncedExam = hasAnnouncedExam
        self.isOnline = isOnline
        self.colorHex = colorHex
        self.tooltipHTML = tooltipHTML
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? Int.random(in: 100_000...999_999)
        self.datumRaw = (try? c.decodeIfPresent(String.self, forKey: .datumRaw)) ?? ""
        self.startRaw = (try? c.decodeIfPresent(String.self, forKey: .startRaw)) ?? ""
        self.endRaw = (try? c.decodeIfPresent(String.self, forKey: .endRaw)) ?? ""
        self.periodNumber = try? c.decodeIfPresent(Int.self, forKey: .periodNumber)
        self.periodLabel = try? c.decodeIfPresent(String.self, forKey: .periodLabel)
        self.oraType = (try? c.decodeIfPresent(Int.self, forKey: .oraType)) ?? 1
        self.subject = try? c.decodeIfPresent(String.self, forKey: .subject)
        self.subjectCategory = try? c.decodeIfPresent(String.self, forKey: .subjectCategory)
        self.topic = try? c.decodeIfPresent(String.self, forKey: .topic)
        self.title = try? c.decodeIfPresent(String.self, forKey: .title)
        self.recurrence = try? c.decodeIfPresent(String.self, forKey: .recurrence)
        self.isCancelled = (try? c.decodeIfPresent(Bool.self, forKey: .isCancelled)) ?? false
        self.isDeleted = (try? c.decodeIfPresent(Bool.self, forKey: .isDeleted)) ?? false
        self.substitutionId = try? c.decodeIfPresent(Int.self, forKey: .substitutionId)
        self.hasHomework = (try? c.decodeIfPresent(Bool.self, forKey: .hasHomework)) ?? false
        self.isHomeworkDone = (try? c.decodeIfPresent(Bool.self, forKey: .isHomeworkDone)) ?? false
        self.isHomeworkOverdue = (try? c.decodeIfPresent(Bool.self, forKey: .isHomeworkOverdue)) ?? false
        self.hasAnnouncedExam = (try? c.decodeIfPresent(Bool.self, forKey: .hasAnnouncedExam)) ?? false
        self.isOnline = (try? c.decodeIfPresent(Bool.self, forKey: .isOnline)) ?? false
        self.colorHex = try? c.decodeIfPresent(String.self, forKey: .colorHex)
        self.tooltipHTML = try? c.decodeIfPresent(String.self, forKey: .tooltipHTML)
    }

    public var date: Date? { KretaDateParser.parse(datumRaw) ?? startDate }
    public var startDate: Date? { KretaDateParser.parse(startRaw) }
    public var endDate: Date? { KretaDateParser.parse(endRaw) }

    public var state: LessonState {
        if isCancelled || oraType == 6 { return .cancelled }
        if oraType == 2 { return .held }
        return .scheduled
    }

    public var isSubstituted: Bool { substitutionId != nil }

    /// Parses KRÉTA's 3-line `title` field: Line 1 = Subject-Group, Line 2 = Teacher, Line 3 = (Classroom).
    private var titleLines: [String] {
        (title ?? "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public var displaySubject: String {
        if let subject = subject?.trimmingCharacters(in: .whitespacesAndNewlines), !subject.isEmpty {
            return subject
        }
        if let category = subjectCategory?.trimmingCharacters(in: .whitespacesAndNewlines), !category.isEmpty {
            return category
        }
        return titleLines.first ?? "—"
    }

    public var classGroup: String? {
        guard let first = titleLines.first, let dash = first.firstIndex(of: "-") else { return nil }
        let suffix = first[first.index(after: dash)...].trimmingCharacters(in: .whitespaces)
        return suffix.isEmpty ? nil : suffix
    }

    public var teacherName: String? {
        guard titleLines.count >= 2 else { return nil }
        return titleLines[1]
    }

    public var classroom: String? {
        guard titleLines.count >= 3 else { return nil }
        return titleLines[2]
            .trimmingCharacters(in: CharacterSet(charactersIn: "() "))
    }

    public var cleanTopic: String? {
        guard let t = topic?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    public func isOngoing(at now: Date = Date()) -> Bool {
        guard state != .cancelled, let s = startDate, let e = endDate else { return false }
        return now >= s && now <= e
    }

    public func progress(at now: Date = Date()) -> Double {
        guard let s = startDate, let e = endDate else { return 0 }
        let total = e.timeIntervalSince(s)
        guard total > 0 else { return 0 }
        return min(max(now.timeIntervalSince(s) / total, 0), 1)
    }
}

/// Verified response item from `GET /api/InformaciokTanorakApi/GetTanitasiOraGrid`.
public struct LoggedLesson: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let dateRaw: String
    public let subjectName: String
    public let teacherName: String?
    public let classroomName: String?
    public let classGroupName: String?
    public let periodNumber: Int?
    public let topic: String?

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case dateRaw = "Datum"
        case subjectName = "TargyNev"
        case teacherName = "TanarNev"
        case classroomName = "HelyNev"
        case classGroupName = "OsztCsopNev"
        case periodNumber = "OraSorsz"
        case topic = "Tema"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? 0
        self.dateRaw = (try? c.decodeIfPresent(String.self, forKey: .dateRaw)) ?? ""
        self.subjectName = (try? c.decodeIfPresent(String.self, forKey: .subjectName)) ?? "—"
        self.teacherName = try? c.decodeIfPresent(String.self, forKey: .teacherName)
        self.classroomName = try? c.decodeIfPresent(String.self, forKey: .classroomName)
        self.classGroupName = try? c.decodeIfPresent(String.self, forKey: .classGroupName)
        self.periodNumber = try? c.decodeIfPresent(Int.self, forKey: .periodNumber)
        self.topic = try? c.decodeIfPresent(String.self, forKey: .topic)
    }
}
