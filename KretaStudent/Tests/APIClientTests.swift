import XCTest
@testable import KretaStudent

private final class MockURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

final class APIClientTests: XCTestCase {
    private var client: KretaAPIClient!
    private var dummySession: StudentSession!

    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let urlSession = URLSession(configuration: config)
        client = KretaAPIClient(session: urlSession)
        dummySession = StudentSession(
            instituteCode: "minta-gimnazium",
            instituteName: "Minta",
            portalCookies: [StoredCookie(name: "kreta.application", value: "test-cookie", domain: "minta-gimnazium.e-kreta.hu")],
            bffCookies: [StoredCookie(name: "bff", value: "test-bff", domain: "eugyintezes.e-kreta.hu")],
            isDemo: false
        )
    }

    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    func testPortalRequestIncludesAjaxAndCookieHeaders() throws {
        let req = try client.buildRequest(for: .absences(), studentSession: dummySession)
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-Requested-With"), "XMLHttpRequest")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Cookie"), "kreta.application=test-cookie")
    }

    func testBffRequestIncludesCSRFHeader() throws {
        let req = try client.buildRequest(for: .inboxMessages(), studentSession: dummySession)
        XCTAssertEqual(req.value(forHTTPHeaderField: "X-CSRF"), "1")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Cookie"), "bff=test-bff")
    }

    func testUnauthorizedStatusMapsToSessionExpired() async {
        MockURLProtocol.requestHandler = { req in
            let resp = HTTPURLResponse(url: req.url!, statusCode: 401, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            return (resp, Data())
        }

        do {
            _ = try await client.fetchData(.schoolWeeks(), studentSession: dummySession)
            XCTFail("Expected sessionExpired")
        } catch let err as KretaError {
            XCTAssertEqual(err, .sessionExpired)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testKendoErrorsFieldSurfacesTypedError() async {
        MockURLProtocol.requestHandler = { req in
            let resp = HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            let body = #"{"Data":[],"Total":0,"Errors":"Backend error"}"#.data(using: .utf8)!
            return (resp, body)
        }

        do {
            _ = try await client.fetchKendoGrid(.absences(), itemType: AbsenceItem.self, studentSession: dummySession)
            XCTFail("Expected kendoError")
        } catch let err as KretaError {
            XCTAssertEqual(err, .kendoError("Backend error"))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}
