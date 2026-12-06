"""CLI runner executing verified KRÉTA endpoint checks and generating Markdown + JSON reports."""

import argparse
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Dict, List

from .client import KretaTestClient
from .mock_server import MockKretaServer
from .schemas import validate_endpoint_payload

UNVERIFIABLE_ENDPOINTS = [
    ("GET", "https://<institute>.e-kreta.hu/ellenorzo/V3/*", "Unavailable: KRÉTA Mobile v3 API was not present in supplied captures."),
    ("GET", "https://eugyintezes.e-kreta.hu/api/v1/uzenet/postaladaelemek/{id}", "Unavailable: Full message detail body request was not captured."),
    ("POST", "https://eugyintezes.e-kreta.hu/api/v1/uzenet/*", "Unavailable: Message compose/reply/delete endpoints were not captured."),
    ("POST", "https://<institute>.e-kreta.hu/api/TanuloHaziFeladatApi/*", "Unavailable: Server-side homework completion write endpoint was not captured."),
    ("GET", "https://files.e-kreta.hu/*", "Unavailable: Binary attachment download flow was referenced in /api/v1/status but not captured."),
]


def run_suite(client: KretaTestClient) -> Dict[str, Any]:
    checks: List[Dict[str, Any]] = []

    def record(name: str, trace, schema_name: str = "") -> None:
        validation = None
        passed = trace.status == 200
        if schema_name and trace.parsed_json is not None:
            res = validate_endpoint_payload(schema_name, trace.parsed_json)
            validation = res.to_dict()
            passed = passed and res.valid
        elif schema_name:
            passed = False
        checks.append(
            {
                "name": name,
                "method": trace.method,
                "url": trace.url,
                "status": trace.status,
                "elapsed_ms": trace.elapsed_ms,
                "response_bytes": trace.response_bytes,
                "request_headers": trace.request_headers,
                "passed": passed,
                "validation": validation,
            }
        )

    record("Institution Search", client.search_institutes("minta"))
    record("Change Role (Ellenorzo)", client.change_role("Ellenorzo"))
    record("Layout Information", client.get_layout_information(), "layout_information")
    record("Session Remaining Time", client.get_remaining_time())
    record("Unread Message Recheck", client.recheck_messages())
    record("Maintenance Warning", client.get_maintenance_warning())
    record("School Weeks", client.get_school_weeks(), "school_weeks")
    record("Student Timetable", client.get_timetable("2026-12-07", "2026-12-12"), "timetable")
    record("Logged Lessons Grid", client.get_lessons_grid(), "lessons_grid")

    bootstrap = client.get_grades_bootstrap()
    tanulo_id = bootstrap.get("tanuloId", "999001")
    feladat_id = bootstrap.get("oktatasiNevelesiFeladatId", "7895")
    csoport_id = int(bootstrap.get("tanuloCsoportId", "1035400"))

    record("Grades Summary Grid", client.get_grades_summary(tanulo_id, feladat_id, csoport_id), "grades_summary")
    record("Grades Subject Detail", client.get_grades_detail(2001, feladat_id, csoport_id), "grades_detail")
    record("Announced Exams Grid", client.get_announced_exams(), "exams_grid")
    record("Homework Grid (Partially Verified)", client.get_homework(), "homework_grid")
    record("Absences Grid", client.get_absences(), "absences_grid")
    record("Teacher Notes Grid", client.get_notes(), "notes_grid")
    record("Noticeboard Entries", client.get_noticeboard(), "noticeboard_more")
    record("Institution Locations", client.get_institution_locations(), "institution_locations")
    record("eÜgyintézés BFF User", client.get_bff_user(), "bff_user")
    record("eÜgyintézés Institution", client.get_bff_institution(), "bff_institution")
    record("eÜgyintézés Inbox Messages", client.get_inbox_messages(), "bff_messages_inbox")

    passed_count = sum(1 for c in checks if c["passed"])
    return {
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "total_checks": len(checks),
        "passed_checks": passed_count,
        "failed_checks": len(checks) - passed_count,
        "checks": checks,
        "unverifiable_endpoints": [
            {"method": m, "url": u, "reason": r} for m, u, r in UNVERIFIABLE_ENDPOINTS
        ],
    }


def format_markdown_report(report: Dict[str, Any]) -> str:
    lines = [
        "# KRÉTA API Validation Report",
        "",
        f"- **Generated:** {report['generated_at']}",
        f"- **Summary:** {report['passed_checks']}/{report['total_checks']} passed ({report['failed_checks']} failed)",
        "",
        "## Verified & Partially Verified Endpoints",
        "",
        "| Check | Method | Status | Bytes | Latency (ms) | Schema | Result |",
        "|---|---|---:|---:|---:|---|---|",
    ]
    for c in report["checks"]:
        schema_note = "N/A"
        if c["validation"]:
            v = c["validation"]
            if v["valid"]:
                drift = f" ({len(v['unexpected_fields'])} drift)" if v["unexpected_fields"] else ""
                schema_note = f"OK{drift}"
            else:
                schema_note = f"FAIL ({len(v['missing_required'])} missing, {len(v['type_mismatches'])} type)"
        status_badge = "PASS" if c["passed"] else "FAIL"
        lines.append(
            f"| {c['name']} | `{c['method']}` | {c['status']} | {c['response_bytes']} | {c['elapsed_ms']} | {schema_note} | **{status_badge}** |"
        )

    lines.extend(
        [
            "",
            "## Unverifiable / Unavailable Endpoints",
            "",
            "| Method | Endpoint | Reason |",
            "|---|---|---|",
        ]
    )
    for item in report["unverifiable_endpoints"]:
        lines.append(f"| `{item['method']}` | `{item['url']}` | {item['reason']} |")

    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser(description="Run KRÉTA API validation suite.")
    parser.add_argument("--mode", choices=["mock"], default="mock", help="Run against sanitized local mock server.")
    parser.add_argument("--report-dir", default="reports", help="Directory for Markdown/JSON reports.")
    args = parser.parse_args()

    out_dir = Path(args.report_dir)
    out_dir.mkdir(parents=True, exist_ok=True)

    with MockKretaServer() as srv:
        client = KretaTestClient(
            portal_base_url=srv.base_url,
            portal_cookie=srv.state.valid_portal_cookie,
            bff_cookie=srv.state.valid_bff_cookie,
        )
        report = run_suite(client)

    (out_dir / "mock-validation-report.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    md = format_markdown_report(report)
    (out_dir / "mock-validation-report.md").write_text(md, encoding="utf-8")
    print(md)
    return 0 if report["failed_checks"] == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())
