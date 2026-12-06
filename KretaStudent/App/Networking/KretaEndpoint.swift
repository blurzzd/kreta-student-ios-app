import Foundation

public enum KretaHostKind: Sendable {
    case directory   // https://intezmenykereso.e-kreta.hu
    case portal      // https://<institute>.e-kreta.hu
    case bff         // https://eugyintezes.e-kreta.hu
}

public enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
}

/// Type-safe representation of verified & partially verified KRÉTA endpoints.
public struct KretaEndpoint: Sendable {
    public let hostKind: KretaHostKind
    public let method: HTTPMethod
    public let path: String
    public let queryItems: [URLQueryItem]
    public let jsonBody: Data?
    public let isAjax: Bool
    public let refererPath: String?

    public init(
        hostKind: KretaHostKind,
        method: HTTPMethod = .get,
        path: String,
        queryItems: [URLQueryItem] = [],
        jsonBody: Data? = nil,
        isAjax: Bool = true,
        refererPath: String? = nil
    ) {
        self.hostKind = hostKind
        self.method = method
        self.path = path
        self.queryItems = queryItems
        self.jsonBody = jsonBody
        self.isAjax = isAjax
        self.refererPath = refererPath
    }

    // MARK: - Verified Directory Endpoint
    public static func searchInstitutes(query: String) -> KretaEndpoint {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? query
        return KretaEndpoint(
            hostKind: .directory,
            method: .get,
            path: "/instituteSelector/\(encoded)",
            queryItems: [URLQueryItem(name: "showOnlyLive", value: "true")],
            isAjax: false
        )
    }

    // MARK: - Verified Portal Session & Layout
    public static func changeRole(_ role: String = "Ellenorzo") -> KretaEndpoint {
        let body = try? JSONSerialization.data(withJSONObject: ["Role": role])
        return KretaEndpoint(
            hostKind: .portal,
            method: .post,
            path: "/Adminisztracio/SzerepkorValaszto/ChangeRole",
            jsonBody: body,
            refererPath: "/Adminisztracio/BelepesKezelo"
        )
    }

    public static func layoutInformation(url: String = "/Intezmeny/Faliujsag") -> KretaEndpoint {
        let body = try? JSONSerialization.data(withJSONObject: ["url": url])
        return KretaEndpoint(
            hostKind: .portal,
            method: .post,
            path: "/Layout/GetLayoutInformation",
            jsonBody: body,
            refererPath: "/Intezmeny/Faliujsag"
        )
    }

    public static func remainingSessionTime() -> KretaEndpoint {
        KretaEndpoint(hostKind: .portal, method: .post, path: "/Layout/GetRemainingTime", refererPath: "/Intezmeny/Faliujsag")
    }

    public static func unreadMessagesRecheck() -> KretaEndpoint {
        KretaEndpoint(hostKind: .portal, method: .post, path: "/Home/EUgyUzenetekRecheck", refererPath: "/Intezmeny/Faliujsag")
    }

    public static func maintenanceWarning() -> KretaEndpoint {
        KretaEndpoint(hostKind: .portal, method: .post, path: "/Home/GetIsFrissitesWarrning", refererPath: "/Intezmeny/Faliujsag")
    }

    // MARK: - Verified Timetable & Lessons
    public static func schoolWeeks() -> KretaEndpoint {
        KretaEndpoint(hostKind: .portal, path: "/api/CalendarApi/GetTanevHetek", refererPath: "/Orarend/InformaciokOrarend")
    }

    public static func timetable(start: Date, end: Date) -> KretaEndpoint {
        KretaEndpoint(
            hostKind: .portal,
            path: "/api/CalendarApi/GetTanuloOrarend",
            queryItems: [
                URLQueryItem(name: "tanarId", value: "-1"),
                URLQueryItem(name: "osztalyCsoportId", value: "-1"),
                URLQueryItem(name: "tanuloId", value: "-1"),
                URLQueryItem(name: "teremId", value: "-1"),
                URLQueryItem(name: "kellCsengetesiRendMegjelenites", value: "false"),
                URLQueryItem(name: "csakOrarendiOra", value: "false"),
                URLQueryItem(name: "kellTanoranKivuliFoglalkozasok", value: "false"),
                URLQueryItem(name: "kellTevekenysegek", value: "false"),
                URLQueryItem(name: "kellTanevRendje", value: "true"),
                URLQueryItem(name: "szuresTanevRendjeAlapjan", value: "false"),
                URLQueryItem(name: "kellOraTemaTooltip", value: "True"),
                URLQueryItem(name: "start", value: KretaDateParser.apiDateString(from: start)),
                URLQueryItem(name: "end", value: KretaDateParser.apiDateString(from: end))
            ],
            refererPath: "/Orarend/InformaciokOrarend"
        )
    }

    // MARK: - Verified Grades
    public static func gradesBootstrapPage() -> KretaEndpoint {
        KretaEndpoint(hostKind: .portal, path: "/TanuloErtekeles/Osztalyzatok", isAjax: false)
    }

    public static func gradesSummary(params: GradesBootstrapParams) -> KretaEndpoint {
        let payload: [String: Any] = [
            "tanuloId": params.tanuloId,
            "oktatasiNevelesiFeladatId": params.oktatasiNevelesiFeladatId,
            "isOsztalyAtlagMegjelenik": params.isOsztalyAtlagMegjelenik ? "True" : "False",
            "tanuloCsoportId": params.tanuloCsoportId
        ]
        let dataJSON = (try? JSONSerialization.data(withJSONObject: payload))
            .flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        return KretaEndpoint(
            hostKind: .portal,
            path: "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloGridTanuloView",
            queryItems: [URLQueryItem(name: "data", value: dataJSON)],
            refererPath: "/TanuloErtekeles/Osztalyzatok"
        )
    }

    public static func gradesDetail(subjectId: Int, params: GradesBootstrapParams) -> KretaEndpoint {
        KretaEndpoint(
            hostKind: .portal,
            path: "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloDetailGridTanuloView",
            queryItems: [
                URLQueryItem(name: "TantargyId", value: String(subjectId)),
                URLQueryItem(name: "OktatasiNevelesiFeladatId", value: params.oktatasiNevelesiFeladatId),
                URLQueryItem(name: "TanuloCsoportId", value: String(params.tanuloCsoportId)),
                URLQueryItem(name: "data", value: "{}")
            ],
            refererPath: "/TanuloErtekeles/Osztalyzatok"
        )
    }

    // MARK: - Exams, Homework, Attendance, Notes, Noticeboard, Institution
    public static func announcedExams(hidePast: Bool = true) -> KretaEndpoint {
        let filter = "{\"RegiSzamonkeresekElrejtese\":\(hidePast ? "true" : "false")}"
        return KretaEndpoint(
            hostKind: .portal,
            path: "/api/TanuloBejelentettSzamonkeresekApi/GetBejelentettSzamonkeresekGrid",
            queryItems: [
                URLQueryItem(name: "sort", value: "SzamonkeresDatuma-asc~Oraszam-asc"),
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pageSize", value: "100"),
                URLQueryItem(name: "data", value: filter)
            ],
            refererPath: "/Tanulo/TanuloBejelentettSzamonkeresek"
        )
    }

    public static func homework(hidePast: Bool = true) -> KretaEndpoint {
        let filter = "{\"RegiHaziFeladatokElrejtese\":\(hidePast ? "true" : "false")}"
        return KretaEndpoint(
            hostKind: .portal,
            path: "/api/TanuloHaziFeladatApi/GetTanulotHaziFeladatGrid",
            queryItems: [
                URLQueryItem(name: "sort", value: "HaziFeladatHatarido-asc"),
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pageSize", value: "100"),
                URLQueryItem(name: "data", value: filter)
            ],
            refererPath: "/Tanulo/TanuloHaziFeladat"
        )
    }

    public static func absences() -> KretaEndpoint {
        KretaEndpoint(
            hostKind: .portal,
            path: "/api/HianyzasokApi/GetHianyzasGrid",
            queryItems: [
                URLQueryItem(name: "sort", value: "MulasztasDatum-desc"),
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pageSize", value: "100"),
                URLQueryItem(name: "data", value: "{}")
            ],
            refererPath: "/Hianyzas/Hianyzasok"
        )
    }

    public static func teacherNotes() -> KretaEndpoint {
        KretaEndpoint(
            hostKind: .portal,
            path: "/api/FeljegyzesekApi/GetInformaciokFeljegyzesekGrid",
            queryItems: [
                URLQueryItem(name: "sort", value: "Datum-desc"),
                URLQueryItem(name: "data", value: "{}")
            ],
            refererPath: "/TanuloErtekeles/InformaciokFeljegyzesek"
        )
    }

    public static func noticeboard(startIndex: Int = 0, range: Int = 10) -> KretaEndpoint {
        KretaEndpoint(
            hostKind: .portal,
            path: "/Intezmeny/Faliujsag/GetMoreEntries",
            queryItems: [
                URLQueryItem(name: "startindex", value: String(startIndex)),
                URLQueryItem(name: "range", value: String(range))
            ],
            refererPath: "/Intezmeny/Faliujsag"
        )
    }

    public static func institutionLocations() -> KretaEndpoint {
        KretaEndpoint(
            hostKind: .portal,
            path: "/api/IntezmenyApi/GetIntezmenyMukodesiHelyGrid",
            queryItems: [
                URLQueryItem(name: "page", value: "1"),
                URLQueryItem(name: "pageSize", value: "100"),
                URLQueryItem(name: "data", value: "{}")
            ],
            refererPath: "/Intezmeny/InformaciokIntezmeny"
        )
    }

    // MARK: - Verified eÜgyintézés BFF
    public static func inboxMessages(page: Int = 1, pageSize: Int = 20) -> KretaEndpoint {
        let body = try? JSONSerialization.data(withJSONObject: [
            "pageNumber": page,
            "pageSize": pageSize,
            "sortBy": "kuldesDatum",
            "sortOrder": "desc"
        ])
        return KretaEndpoint(
            hostKind: .bff,
            method: .post,
            path: "/api/v1/uzenet/postaladaelemek/beerkezett",
            jsonBody: body,
            refererPath: "/"
        )
    }
}
