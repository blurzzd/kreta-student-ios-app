"""Automated test suite for all verified KRÉTA endpoints, error handling, and schema drift."""

import unittest

from kreta_tester.client import KretaTestClient
from kreta_tester.mock_server import MockKretaServer, MockKretaState
from kreta_tester.runner import format_markdown_report, run_suite
from kreta_tester.schemas import validate_endpoint_payload


class KretaVerifiedEndpointsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.state = MockKretaState()
        self.server = MockKretaServer(self.state)
        self.server.__enter__()
        self.client = KretaTestClient(
            portal_base_url=self.server.base_url,
            portal_cookie=self.state.valid_portal_cookie,
            bff_cookie=self.state.valid_bff_cookie,
        )

    def tearDown(self) -> None:
        self.server.__exit__(None, None, None)

    def test_full_verified_endpoint_suite_passes(self) -> None:
        report = run_suite(self.client)
        self.assertEqual(report["failed_checks"], 0, msg=format_markdown_report(report))
        self.assertGreaterEqual(report["passed_checks"], 19)
        self.assertTrue(len(report["unverifiable_endpoints"]) >= 4)

    def test_institution_search_returns_dropdown_items(self) -> None:
        trace = self.client.search_institutes("minta")
        self.assertEqual(trace.status, 200)
        self.assertIn('data-val="minta-gimnazium"', trace.text_preview)

    def test_cookie_header_is_sanitized_in_traces(self) -> None:
        trace = self.client.get_school_weeks()
        self.assertEqual(trace.status, 200)
        self.assertTrue(trace.request_headers["Cookie"].startswith("<redacted"))
        self.assertNotIn(self.state.valid_portal_cookie, trace.request_headers["Cookie"])

    def test_expired_session_returns_401_for_ajax(self) -> None:
        self.state.simulate_expired_session = True
        trace = self.client.get_timetable("2026-12-07", "2026-12-12")
        self.assertEqual(trace.status, 401)
        self.assertEqual(trace.parsed_json["error"], "session_expired")

    def test_missing_portal_cookie_rejected(self) -> None:
        unauth_client = KretaTestClient(portal_base_url=self.server.base_url, portal_cookie=None)
        trace = unauth_client.get_absences()
        self.assertEqual(trace.status, 401)

    def test_missing_csrf_header_on_bff_rejected(self) -> None:
        trace = self.client._request(
            "GET",
            self.server.base_url,
            "/api/bff/user",
            extra_headers={},
            cookie=f"bff={self.state.valid_bff_cookie}",
        )
        self.assertEqual(trace.status, 403)

    def test_kendo_grid_error_detected_by_validator(self) -> None:
        self.state.simulate_kendo_error = True
        trace = self.client.get_absences()
        self.assertEqual(trace.status, 200)
        res = validate_endpoint_payload("absences_grid", trace.parsed_json)
        self.assertFalse(res.valid)
        self.assertTrue(any("Errors" in n for n in res.notes))

    def test_empty_grades_collection_validates_cleanly(self) -> None:
        self.state.simulate_empty_grades = True
        trace = self.client.get_grades_summary("999001", "7895", 1035400)
        self.assertEqual(trace.status, 200)
        res = validate_endpoint_payload("grades_summary", trace.parsed_json)
        self.assertTrue(res.valid)
        self.assertTrue(any("empty" in n.lower() for n in res.notes))

    def test_schema_drift_detects_missing_and_unexpected_fields(self) -> None:
        mutated = [
            {
                "id": 123,
                "datum": "2026-12-07T00:00:00",
                "start": "2026-12-07T08:00:00",
                # missing 'end' and 'oraType'
                "isElmaradt": False,
                "hasHaziFeladat": False,
                "hasBejelentettSzamonkeres": False,
                "brandNewUnexpectedField": "hello",
            }
        ]
        res = validate_endpoint_payload("timetable", mutated)
        self.assertFalse(res.valid)
        self.assertIn("[0].end", res.missing_required)
        self.assertIn("[0].oraType", res.missing_required)
        self.assertIn("brandNewUnexpectedField", res.unexpected_fields)

    def test_maintenance_warning_flag(self) -> None:
        self.state.simulate_maintenance = True
        trace = self.client.get_maintenance_warning()
        self.assertEqual(trace.status, 200)
        self.assertTrue(trace.parsed_json["isFrissites"])
        self.assertEqual(trace.parsed_json["duration"], 15)


if __name__ == "__main__":
    unittest.main()
