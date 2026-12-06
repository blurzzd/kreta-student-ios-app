"""Sanitized KRÉTA API test client with request/response trace recording."""

import json
import re
import time
from dataclasses import dataclass
from typing import Any, Dict, List, Optional
from urllib.parse import urlencode
from urllib.request import Request, urlopen
from urllib.error import HTTPError


@dataclass
class HttpTrace:
    method: str
    url: str
    status: int
    elapsed_ms: float
    request_headers: Dict[str, str]
    response_bytes: int
    parsed_json: Optional[Any] = None
    text_preview: str = ""


SENSITIVE_HEADERS = {"cookie", "authorization", "set-cookie"}


def sanitize_headers(headers: Dict[str, str]) -> Dict[str, str]:
    out: Dict[str, str] = {}
    for k, v in headers.items():
        if k.lower() in SENSITIVE_HEADERS:
            out[k] = f"<redacted len={len(v)}>"
        else:
            out[k] = v
    return out


class KretaTestClient:
    def __init__(
        self,
        portal_base_url: str,
        bff_base_url: Optional[str] = None,
        directory_base_url: Optional[str] = None,
        portal_cookie: Optional[str] = None,
        bff_cookie: Optional[str] = None,
        timeout_seconds: float = 10.0,
    ) -> None:
        self.portal_base_url = portal_base_url.rstrip("/")
        self.bff_base_url = (bff_base_url or portal_base_url).rstrip("/")
        self.directory_base_url = (directory_base_url or portal_base_url).rstrip("/")
        self.portal_cookie = portal_cookie
        self.bff_cookie = bff_cookie
        self.timeout_seconds = timeout_seconds
        self.traces: List[HttpTrace] = []

    def _request(
        self,
        method: str,
        base_url: str,
        path: str,
        query: Optional[Dict[str, Any]] = None,
        json_body: Optional[Dict[str, Any]] = None,
        extra_headers: Optional[Dict[str, str]] = None,
        cookie: Optional[str] = None,
    ) -> HttpTrace:
        url = f"{base_url}{path}"
        if query:
            url = f"{url}?{urlencode(query)}"

        headers: Dict[str, str] = {
            "User-Agent": "KretaStudentAPITester/1.0",
            "Accept": "application/json, text/javascript, */*; q=0.01",
        }
        if extra_headers:
            headers.update(extra_headers)
        if cookie:
            headers["Cookie"] = cookie

        data: Optional[bytes] = None
        if json_body is not None:
            data = json.dumps(json_body).encode("utf-8")
            headers.setdefault("Content-Type", "application/json; charset=UTF-8")

        req = Request(url, data=data, headers=headers, method=method)
        t0 = time.perf_counter()
        try:
            with urlopen(req, timeout=self.timeout_seconds) as resp:
                status = resp.status
                raw = resp.read()
        except HTTPError as err:
            status = err.code
            raw = err.read()
        elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 2)

        parsed = None
        text = raw.decode("utf-8", errors="replace")
        try:
            parsed = json.loads(text)
        except Exception:
            parsed = None

        trace = HttpTrace(
            method=method,
            url=url,
            status=status,
            elapsed_ms=elapsed_ms,
            request_headers=sanitize_headers(headers),
            response_bytes=len(raw),
            parsed_json=parsed,
            text_preview=text[:160],
        )
        self.traces.append(trace)
        return trace

    def _portal_headers(self) -> Dict[str, str]:
        return {"X-Requested-With": "XMLHttpRequest", "Referer": f"{self.portal_base_url}/"}

    def _bff_headers(self) -> Dict[str, str]:
        return {"X-CSRF": "1", "Referer": f"{self.bff_base_url}/"}

    def _portal_cookie_hdr(self) -> Optional[str]:
        return f"kreta.application={self.portal_cookie}" if self.portal_cookie else None

    def _bff_cookie_hdr(self) -> Optional[str]:
        return f"bff={self.bff_cookie}" if self.bff_cookie else None

    # --- Public Directory ---
    def search_institutes(self, query: str) -> HttpTrace:
        return self._request("GET", self.directory_base_url, f"/instituteSelector/{query}", query={"showOnlyLive": "true"})

    # --- Portal Session & Layout ---
    def change_role(self, role: str = "Ellenorzo") -> HttpTrace:
        return self._request(
            "POST",
            self.portal_base_url,
            "/Adminisztracio/SzerepkorValaszto/ChangeRole",
            json_body={"Role": role},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_layout_information(self, url: str = "/Intezmeny/Faliujsag") -> HttpTrace:
        return self._request(
            "POST",
            self.portal_base_url,
            "/Layout/GetLayoutInformation",
            json_body={"url": url},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_remaining_time(self) -> HttpTrace:
        return self._request(
            "POST",
            self.portal_base_url,
            "/Layout/GetRemainingTime",
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def recheck_messages(self) -> HttpTrace:
        return self._request(
            "POST",
            self.portal_base_url,
            "/Home/EUgyUzenetekRecheck",
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_maintenance_warning(self) -> HttpTrace:
        return self._request(
            "POST",
            self.portal_base_url,
            "/Home/GetIsFrissitesWarrning",
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    # --- Timetable & Lessons ---
    def get_school_weeks(self) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/CalendarApi/GetTanevHetek",
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_timetable(self, start: str, end: str) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/CalendarApi/GetTanuloOrarend",
            query={
                "tanarId": "-1",
                "osztalyCsoportId": "-1",
                "tanuloId": "-1",
                "teremId": "-1",
                "kellCsengetesiRendMegjelenites": "false",
                "csakOrarendiOra": "false",
                "kellTanoranKivuliFoglalkozasok": "false",
                "kellTevekenysegek": "false",
                "kellTanevRendje": "true",
                "szuresTanevRendjeAlapjan": "false",
                "kellOraTemaTooltip": "True",
                "start": start,
                "end": end,
            },
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_lessons_grid(self, page: int = 1, page_size: int = 100) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/InformaciokTanorakApi/GetTanitasiOraGrid",
            query={"sort": "Datum-desc~OraSorsz-desc", "page": page, "pageSize": page_size, "data": "{}"},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    # --- Grades ---
    def get_grades_bootstrap(self) -> Dict[str, str]:
        trace = self._request(
            "GET",
            self.portal_base_url,
            "/TanuloErtekeles/Osztalyzatok",
            cookie=self._portal_cookie_hdr(),
        )
        text = trace.text_preview
        result: Dict[str, str] = {}
        for key in ("tanuloId", "oktatasiNevelesiFeladatId", "tanuloCsoportId", "isOsztalyAtlagMegjelenik"):
            m = re.search(rf'{key}\s*:\s*"?([A-Za-z0-9]+)"?', text)
            if m:
                result[key] = m.group(1)
        return result

    def get_grades_summary(self, tanulo_id: str, feladat_id: str, csoport_id: int) -> HttpTrace:
        data_param = json.dumps(
            {
                "tanuloId": tanulo_id,
                "oktatasiNevelesiFeladatId": feladat_id,
                "isOsztalyAtlagMegjelenik": "True",
                "tanuloCsoportId": csoport_id,
            }
        )
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloGridTanuloView",
            query={"data": data_param},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_grades_detail(self, subject_id: int, feladat_id: str, csoport_id: int) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloDetailGridTanuloView",
            query={
                "TantargyId": subject_id,
                "OktatasiNevelesiFeladatId": feladat_id,
                "TanuloCsoportId": csoport_id,
                "data": "{}",
            },
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    # --- Exams, Homework, Attendance, Notes, Noticeboard, Institution ---
    def get_announced_exams(self, hide_past: bool = True) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/TanuloBejelentettSzamonkeresekApi/GetBejelentettSzamonkeresekGrid",
            query={
                "sort": "SzamonkeresDatuma-asc~Oraszam-asc",
                "page": 1,
                "pageSize": 100,
                "data": json.dumps({"RegiSzamonkeresekElrejtese": hide_past}),
            },
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_homework(self, hide_past: bool = True) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/TanuloHaziFeladatApi/GetTanulotHaziFeladatGrid",
            query={
                "sort": "HaziFeladatHatarido-asc",
                "page": 1,
                "pageSize": 100,
                "data": json.dumps({"RegiHaziFeladatokElrejtese": hide_past}),
            },
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_absences(self) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/HianyzasokApi/GetHianyzasGrid",
            query={"sort": "MulasztasDatum-desc", "page": 1, "pageSize": 100, "data": "{}"},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_notes(self) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/FeljegyzesekApi/GetInformaciokFeljegyzesekGrid",
            query={"sort": "Datum-desc", "data": "{}"},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_noticeboard(self, start_index: int = 0, count: int = 10) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/Intezmeny/Faliujsag/GetMoreEntries",
            query={"startindex": start_index, "range": count},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    def get_institution_locations(self) -> HttpTrace:
        return self._request(
            "GET",
            self.portal_base_url,
            "/api/IntezmenyApi/GetIntezmenyMukodesiHelyGrid",
            query={"page": 1, "pageSize": 100, "data": "{}"},
            extra_headers=self._portal_headers(),
            cookie=self._portal_cookie_hdr(),
        )

    # --- eÜgyintézés BFF ---
    def get_bff_user(self) -> HttpTrace:
        return self._request(
            "GET",
            self.bff_base_url,
            "/api/bff/user",
            extra_headers=self._bff_headers(),
            cookie=self._bff_cookie_hdr(),
        )

    def get_bff_institution(self) -> HttpTrace:
        return self._request(
            "GET",
            self.bff_base_url,
            "/api/v1/ugy/aktualisIntezmenyAdatok",
            extra_headers=self._bff_headers(),
            cookie=self._bff_cookie_hdr(),
        )

    def get_inbox_messages(self, page: int = 1, page_size: int = 20) -> HttpTrace:
        return self._request(
            "POST",
            self.bff_base_url,
            "/api/v1/uzenet/postaladaelemek/beerkezett",
            json_body={"pageNumber": page, "pageSize": page_size, "sortBy": "kuldesDatum", "sortOrder": "desc"},
            extra_headers=self._bff_headers(),
            cookie=self._bff_cookie_hdr(),
        )
