"""Local mock HTTP server simulating verified KRÉTA Web Portal & eÜgyintézés BFF endpoints."""

import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any, Dict, Optional
from urllib.parse import urlparse, parse_qs

FIXTURES_DIR = Path(__file__).resolve().parent.parent / "fixtures"


class MockKretaState:
    def __init__(self) -> None:
        self.require_session_cookie: bool = True
        self.valid_portal_cookie: str = "dummy-portal-session"
        self.valid_bff_cookie: str = "dummy-bff-session"
        self.simulate_expired_session: bool = False
        self.simulate_kendo_error: bool = False
        self.simulate_empty_grades: bool = False
        self.simulate_maintenance: bool = False
        self.active_role: str = "Ellenorzo"


def _load_fixture_bytes(name: str) -> bytes:
    return (FIXTURES_DIR / name).read_bytes()


def _parse_cookies(header: Optional[str]) -> Dict[str, str]:
    cookies: Dict[str, str] = {}
    if not header:
        return cookies
    for part in header.split(";"):
        if "=" in part:
            k, v = part.split("=", 1)
            cookies[k.strip()] = v.strip()
    return cookies


def make_handler(state: MockKretaState):
    class MockKretaHandler(BaseHTTPRequestHandler):
        def log_message(self, format: str, *args: Any) -> None:
            # Silence default stderr spam during tests
            return

        def _send_json(self, status: int, body: Any) -> None:
            raw = body if isinstance(body, (bytes, bytearray)) else json.dumps(body).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _send_text(self, status: int, body: bytes, content_type: str = "text/html; charset=utf-8") -> None:
            self.send_response(status)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def _check_portal_auth(self) -> bool:
            if state.simulate_expired_session:
                if self.headers.get("X-Requested-With") == "XMLHttpRequest":
                    self._send_json(401, {"error": "session_expired"})
                else:
                    self.send_response(302)
                    self.send_header("Location", "https://idp.e-kreta.hu/connect/authorize?client_id=kreta-web")
                    self.end_headers()
                return False
            if not state.require_session_cookie:
                return True
            cookies = _parse_cookies(self.headers.get("Cookie"))
            if cookies.get("kreta.application") != state.valid_portal_cookie:
                self._send_json(401, {"error": "unauthorized"})
                return False
            return True

        def _check_bff_auth(self) -> bool:
            if state.simulate_expired_session:
                self._send_json(401, {"error": "bff_session_expired"})
                return False
            if self.headers.get("X-CSRF") != "1":
                self._send_json(403, {"error": "missing_csrf_header"})
                return False
            if state.require_session_cookie:
                cookies = _parse_cookies(self.headers.get("Cookie"))
                if cookies.get("bff") != state.valid_bff_cookie:
                    self._send_json(401, {"error": "unauthorized_bff"})
                    return False
            return True

        def do_GET(self) -> None:
            parsed = urlparse(self.path)
            path = parsed.path

            # Public institution discovery endpoint
            if path.startswith("/instituteSelector/"):
                self._send_text(200, _load_fixture_bytes("institute_selector.html"))
                return

            # eÜgyintézés BFF endpoints
            if path == "/api/bff/user":
                if not self._check_bff_auth():
                    return
                self._send_json(200, _load_fixture_bytes("bff_user.json"))
                return

            if path == "/api/v1/ugy/aktualisIntezmenyAdatok":
                if not self._check_bff_auth():
                    return
                self._send_json(200, _load_fixture_bytes("bff_institution.json"))
                return

            if path == "/api/v1/rendszeruzenetek":
                if not self._check_bff_auth():
                    return
                self._send_json(200, [])
                return

            if path == "/api/v1/intezmenyek/sajat/modulok":
                if not self._check_bff_auth():
                    return
                self._send_json(200, ["Ugy", "Uzenetek", "Esemenyek"])
                return

            # Portal endpoints
            if not self._check_portal_auth():
                return

            if state.simulate_kendo_error and path.startswith("/api/"):
                self._send_json(200, {"Data": [], "Total": 0, "AggregateResults": None, "Errors": "Simulated server error"})
                return

            routes = {
                "/api/CalendarApi/GetTanevHetek": "school_weeks.json",
                "/api/CalendarApi/GetTanuloOrarend": "timetable.json",
                "/api/InformaciokTanorakApi/GetTanitasiOraGrid": "lessons_grid.json",
                "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloGridTanuloView": "grades_summary.json",
                "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloDetailGridTanuloView": "grades_detail_math.json",
                "/api/TanuloBejelentettSzamonkeresekApi/GetBejelentettSzamonkeresekGrid": "exams_grid.json",
                "/api/TanuloHaziFeladatApi/GetTanulotHaziFeladatGrid": "homework_grid.json",
                "/api/HianyzasokApi/GetHianyzasGrid": "absences_grid.json",
                "/api/FeljegyzesekApi/GetInformaciokFeljegyzesekGrid": "notes_grid.json",
                "/Intezmeny/Faliujsag/GetMoreEntries": "noticeboard_more.json",
                "/api/IntezmenyApi/GetIntezmenyMukodesiHelyGrid": "institution_locations.json",
            }

            if path == "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloGridTanuloView" and state.simulate_empty_grades:
                self._send_json(200, {"Data": [], "Total": 0, "AggregateResults": None, "Errors": None})
                return

            if path in ("/api/InformaciokIgazolasokApi/GetIgazolasGrid", "/api/TanuloKozossegiSzolgalataiApi/GetTanuloKozossegiSzolgalataiGrid"):
                self._send_json(200, {"Data": [], "Total": 0, "AggregateResults": None, "Errors": None})
                return

            if path == "/TanuloErtekeles/Osztalyzatok":
                html = (
                    '<input id="TanuloId" type="hidden" value="999001" />'
                    '<script>var cfg = { tanuloId: "999001", oktatasiNevelesiFeladatId: "7895", '
                    'isOsztalyAtlagMegjelenik: "True", tanuloCsoportId: 1035400 };</script>'
                ).encode("utf-8")
                self._send_text(200, html)
                return

            if path in routes:
                self._send_json(200, _load_fixture_bytes(routes[path]))
                return

            self._send_json(404, {"error": f"Unknown path: {path}"})

        def do_POST(self) -> None:
            parsed = urlparse(self.path)
            path = parsed.path
            length = int(self.headers.get("Content-Length", "0"))
            raw_body = self.rfile.read(length) if length > 0 else b""

            if path == "/api/v1/uzenet/postaladaelemek/beerkezett":
                if not self._check_bff_auth():
                    return
                self._send_json(200, _load_fixture_bytes("bff_messages_inbox.json"))
                return

            if not self._check_portal_auth():
                return

            if path == "/Adminisztracio/SzerepkorValaszto/ChangeRole":
                body = json.loads(raw_body.decode("utf-8") or "{}")
                state.active_role = body.get("Role", "Ellenorzo")
                self._send_json(200, {"Url": "/Intezmeny/Faliujsag", "Success": True})
                return

            if path == "/Layout/GetLayoutInformation":
                self._send_json(200, _load_fixture_bytes("layout_information.json"))
                return

            if path == "/Layout/GetRemainingTime":
                self._send_text(200, b"2700", "text/html; charset=utf-8")
                return

            if path == "/Home/EUgyUzenetekRecheck":
                self._send_json(200, {"cnt": 1, "frequencyRate": 180000})
                return

            if path == "/Home/GetIsFrissitesWarrning":
                self._send_json(
                    200,
                    {"isFrissites": state.simulate_maintenance, "duration": 15 if state.simulate_maintenance else 0, "frequencyRate": 180000},
                )
                return

            self._send_json(404, {"error": f"Unknown POST path: {path}"})

    return MockKretaHandler


class MockKretaServer:
    def __init__(self, state: Optional[MockKretaState] = None) -> None:
        self.state = state or MockKretaState()
        self._httpd = ThreadingHTTPServer(("127.0.0.1", 0), make_handler(self.state))
        self.port = self._httpd.server_address[1]
        self.base_url = f"http://127.0.0.1:{self.port}"
        self._thread = threading.Thread(target=self._httpd.serve_forever, daemon=True)

    def __enter__(self) -> "MockKretaServer":
        self._thread.start()
        return self

    def __exit__(self, exc_type, exc_val, exc_tb) -> None:
        self._httpd.shutdown()
        self._httpd.server_close()
