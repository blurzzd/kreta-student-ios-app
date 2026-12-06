import XCTest
@testable import KretaStudent

final class HTMLUtilitiesTests: XCTestCase {
    func testDecodesHungarianNumericEntities() {
        let raw = "H&#xF3;dmez&#x151;v&#xE1;s&#xE1;rhely &amp; T&#246;rt&#233;nelem"
        XCTAssertEqual(HTMLUtilities.decodeEntities(raw), "Hódmezővásárhely & Történelem")
    }

    func testParsesInstituteSelectorHTML() {
        let html = """
        <li><a href="#" class="dropdown-item" data-val="minta-gimnazium">Minta &#xC1;ltal&#xE1;nos Iskola (minta-gimnazium - 200001/001)</a></li>
        """
        let items = HTMLUtilities.parseInstituteSelectorHTML(html)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].code, "minta-gimnazium")
        XCTAssertEqual(items[0].displayName, "Minta Általános Iskola (minta-gimnazium - 200001/001)")
    }

    func testParsesGradesBootstrapHTML() {
        let html = """
        <script>
          var params = {
            tanuloId: "999001",
            oktatasiNevelesiFeladatId: "7895",
            isOsztalyAtlagMegjelenik: "True",
            tanuloCsoportId: 1035400
          };
        </script>
        """
        let params = HTMLUtilities.parseGradesBootstrapHTML(html)
        XCTAssertEqual(params?.tanuloId, "999001")
        XCTAssertEqual(params?.oktatasiNevelesiFeladatId, "7895")
        XCTAssertEqual(params?.tanuloCsoportId, 1035400)
        XCTAssertEqual(params?.isOsztalyAtlagMegjelenik, true)
    }

    func testStripsHTMLTagsCleanly() {
        let clean = HTMLUtilities.stripHTML("<p>Els&#x151; sor<br />M&#xE1;sodik sor</p>")
        XCTAssertEqual(clean, "Első sor\nMásodik sor")
    }
}
