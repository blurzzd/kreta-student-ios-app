import Foundation

/// Bootstrap parameters parsed from `GET /TanuloErtekeles/Osztalyzatok`.
public struct GradesBootstrapParams: Codable, Equatable, Sendable {
    public let tanuloId: String
    public let oktatasiNevelesiFeladatId: String
    public let tanuloCsoportId: Int
    public let isOsztalyAtlagMegjelenik: Bool

    public init(
        tanuloId: String,
        oktatasiNevelesiFeladatId: String,
        tanuloCsoportId: Int,
        isOsztalyAtlagMegjelenik: Bool = true
    ) {
        self.tanuloId = tanuloId
        self.oktatasiNevelesiFeladatId = oktatasiNevelesiFeladatId
        self.tanuloCsoportId = tanuloCsoportId
        self.isOsztalyAtlagMegjelenik = isOsztalyAtlagMegjelenik
    }
}

/// Verified row from `GET /api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloGridTanuloView`.
public struct SubjectGradeSummary: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let studentId: Int
    public let subjectId: Int
    public let subjectName: String
    public let average: Double?
    public let percentageAverage: Double?
    public let classAverage: Double?
    public let isAverageVisible: Bool
    public let excludedFromAcademicAverage: Bool

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case studentId = "TanuloId"
        case subjectId = "TantargyId"
        case subjectName = "TantargyNev"
        case average = "Atlag"
        case percentageAverage = "AtlagSzazalek"
        case classAverage = "OsztalyAtlag"
        case isAverageVisible = "IsJegyekAtlagaMegjelenik"
        case excludedFromAcademicAverage = "TantargyIsTanulmanyiAtlagbaNemSzamit"
    }

    public init(
        id: Int,
        studentId: Int = 0,
        subjectId: Int,
        subjectName: String,
        average: Double? = nil,
        percentageAverage: Double? = nil,
        classAverage: Double? = nil,
        isAverageVisible: Bool = true,
        excludedFromAcademicAverage: Bool = false
    ) {
        self.id = id
        self.studentId = studentId
        self.subjectId = subjectId
        self.subjectName = subjectName
        self.average = average
        self.percentageAverage = percentageAverage
        self.classAverage = classAverage
        self.isAverageVisible = isAverageVisible
        self.excludedFromAcademicAverage = excludedFromAcademicAverage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? 0
        self.studentId = (try? c.decodeIfPresent(Int.self, forKey: .studentId)) ?? 0
        self.subjectId = (try? c.decodeIfPresent(Int.self, forKey: .subjectId)) ?? 0
        self.subjectName = (try? c.decodeIfPresent(String.self, forKey: .subjectName)) ?? "—"
        self.average = try? c.decodeIfPresent(Double.self, forKey: .average)
        self.percentageAverage = try? c.decodeIfPresent(Double.self, forKey: .percentageAverage)
        self.classAverage = try? c.decodeIfPresent(Double.self, forKey: .classAverage)
        self.isAverageVisible = (try? c.decodeIfPresent(Bool.self, forKey: .isAverageVisible)) ?? true
        self.excludedFromAcademicAverage = (try? c.decodeIfPresent(Bool.self, forKey: .excludedFromAcademicAverage)) ?? false
    }
}

/// Verified item from `GET /api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloDetailGridTanuloView`.
public struct EvaluationItem: Codable, Identifiable, Equatable, Sendable {
    public let id: Int
    public let dateRaw: String
    public let recordedRaw: String?
    public let typeName: String?
    public let modeName: String?
    public let gradeLabel: String?
    public let displayText: String?
    public let percentage: Double?
    public let topic: String?
    public let weightPercent: Int?
    public let teacherName: String?
    public let isDeleted: Bool
    public var subjectName: String?

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case dateRaw = "Datum"
        case recordedRaw = "RogzitesDatum"
        case typeName = "TipusId_DNAME"
        case modeName = "ErtekelesModId_DNAME"
        case gradeLabel = "ErtekelesOsztalyzatId_DNAME"
        case displayText = "TanuloErtekelesText"
        case percentage = "ErtekelesSzazalek"
        case topic = "ErtekelesTema"
        case weightPercent = "Suly"
        case teacherName = "ErtekeloNyomtatasiNev"
        case isDeleted = "Torolt_BOOL"
        case subjectName
    }

    public init(
        id: Int,
        dateRaw: String,
        recordedRaw: String? = nil,
        typeName: String? = nil,
        modeName: String? = nil,
        gradeLabel: String? = nil,
        displayText: String? = nil,
        percentage: Double? = nil,
        topic: String? = nil,
        weightPercent: Int? = 100,
        teacherName: String? = nil,
        isDeleted: Bool = false,
        subjectName: String? = nil
    ) {
        self.id = id
        self.dateRaw = dateRaw
        self.recordedRaw = recordedRaw
        self.typeName = typeName
        self.modeName = modeName
        self.gradeLabel = gradeLabel
        self.displayText = displayText
        self.percentage = percentage
        self.topic = topic
        self.weightPercent = weightPercent
        self.teacherName = teacherName
        self.isDeleted = isDeleted
        self.subjectName = subjectName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decodeIfPresent(Int.self, forKey: .id)) ?? Int.random(in: 1...999_999)
        self.dateRaw = (try? c.decodeIfPresent(String.self, forKey: .dateRaw)) ?? ""
        self.recordedRaw = try? c.decodeIfPresent(String.self, forKey: .recordedRaw)
        self.typeName = try? c.decodeIfPresent(String.self, forKey: .typeName)
        self.modeName = try? c.decodeIfPresent(String.self, forKey: .modeName)
        self.gradeLabel = try? c.decodeIfPresent(String.self, forKey: .gradeLabel)
        self.displayText = try? c.decodeIfPresent(String.self, forKey: .displayText)
        self.percentage = try? c.decodeIfPresent(Double.self, forKey: .percentage)
        self.topic = try? c.decodeIfPresent(String.self, forKey: .topic)
        self.weightPercent = try? c.decodeIfPresent(Int.self, forKey: .weightPercent)
        self.teacherName = try? c.decodeIfPresent(String.self, forKey: .teacherName)
        self.isDeleted = (try? c.decodeIfPresent(Bool.self, forKey: .isDeleted)) ?? false
        self.subjectName = try? c.decodeIfPresent(String.self, forKey: .subjectName)
    }

    public var date: Date? { KretaDateParser.parse(dateRaw) ?? KretaDateParser.parse(recordedRaw) }

    public var numericGrade: Double? {
        GradeCalculator.numericValue(from: gradeLabel) ?? GradeCalculator.numericValue(from: displayText)
    }

    public var shortBadgeText: String {
        if let num = numericGrade {
            return String(Int(num))
        }
        if let pct = percentage {
            return "\(Int(pct.rounded()))%"
        }
        return displayText ?? gradeLabel ?? "—"
    }
}
