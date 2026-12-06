# KRÉTA Verified Endpoint Inventory

Status classification used across this document:
- **Verified**: Observed directly in captures with complete request parameters and non-empty JSON/HTML response payloads.
- **Partially Verified**: Observed directly in captures with `200 OK` and verified request/envelope structure, but the response collection was empty (`[]`) in the captured session; item fields are inferred from the companion Kendo Grid / template HTML in the same capture.
- **Inferred**: Referenced in captured frontend JS/HTML templates, but no HTTP execution was captured.
- **Unavailable**: Not present in the supplied captures (e.g., KRÉTA Mobile v3 REST API, write/mutation endpoints for homework completion, message sending).

---

## 1. Institution Discovery (`https://intezmenykereso.e-kreta.hu`)

| Method | Path | Status | Content-Type | Notes |
|---|---|---|---|---|
| `GET` | `/instituteSelector/{query}?showOnlyLive=true` | **Verified** | `text/html` | Returns `<li><a class="dropdown-item" data-val="{code}">{Name} ({code} - {OM})</a></li>`. |
| `POST` | `/account/redirecttoinstitute` | **Verified** | `302 Redirect` | Form body: `InstituteCode`, `__RequestVerificationToken`. Redirects to `https://{code}.e-kreta.hu`. |

---

## 2. Authentication & Role Management (`https://idp.e-kreta.hu` & `https://<institute>.e-kreta.hu`)

| Method | Host & Path | Status | Content-Type | Notes |
|---|---|---|---|---|
| `GET` | `<institute>/` | **Verified** | `302 Redirect` | Initiates OIDC flow when unauthenticated; redirects to `/Adminisztracio/BelepesKezelo` when authenticated. |
| `GET` | `idp/connect/authorize` | **Verified** | `302 Redirect` | OIDC authorization endpoint (`kreta-web` & `kreta-eugyintezes-js-web`). |
| `GET` | `idp/Account/Login?ReturnUrl=...` | **Verified** | `text/html` | Renders login form with `__RequestVerificationToken`. |
| `POST` | `idp/account/checkpasswordforwhitespaces` | **Verified** | `application/json` | JSON body `{password, username, redirectUri, token}`. Returns `{warnings, hasWarning, succeeded, errors}`. |
| `POST` | `idp/account/login` | **Verified** | `302 Redirect` | Form-encoded login submission. |
| `GET` | `idp/connect/authorize/callback` | **Verified** | `text/html` | Returns auto-submitting `form_post` HTML to `<institute>/`. |
| `POST` | `<institute>/` | **Verified** | `302 Redirect` | Consumes OIDC `code`, `scope`, `state`, `session_state`; sets `kreta.application` cookie. |
| `GET` | `<institute>/Adminisztracio/BelepesKezelo` | **Verified** | `text/html` | Role chooser page. |
| `POST` | `<institute>/Adminisztracio/SzerepkorValaszto/ChangeRole` | **Verified** | `application/json` | Body: `{"Role": "Ellenorzo"}`. Response: `{"Url": "/Intezmeny/Faliujsag", "Success": true}`. |

---

## 3. Session, Layout & Student Context (`https://<institute>.e-kreta.hu`)

| Method | Path | Status | Query / Body | Response |
|---|---|---|---|---|
| `POST` | `/Layout/GetLayoutInformation` | **Verified** | JSON: `{"url": "/Intezmeny/Faliujsag"}` | JSON: `OrganizationName`, `HomePageUrl`, `UserMenu` (`UserName`, `MessageCount`, `EventCount`, `ProfilImgSrc`, `UserMenuItems`, `NeedPopupId`, `NeedPopupAzonosito`). |
| `POST` | `/Layout/GetRemainingTime` | **Verified** | Empty body | Plain text integer seconds (`2700`). |
| `POST` | `/Home/EUgyUzenetekRecheck` | **Verified** | Empty body | JSON: `{"cnt": 0, "frequencyRate": 180000}`. |
| `POST` | `/Home/GetIsFrissitesWarrning` | **Verified** | Empty body | JSON: `{"isFrissites": false, "duration": 0, "frequencyRate": 180000}`. |
| `POST` | `/Layout/DashboardUzenetPopup` | **Verified** | Form data | HTML popup announcement snippet. |
| `POST` | `/Layout/UpdateConstDashboardPopupClose` | **Verified** | Form data | `200 OK` empty body; dismisses popup. |

---

## 4. Timetable & Lessons (`https://<institute>.e-kreta.hu`)

| Method | Path | Status | Query Parameters | Response |
|---|---|---|---|---|
| `GET` | `/api/CalendarApi/GetTanevHetek` | **Verified** | `_` (cache-buster ms) | JSON array of school year weeks (`Value` ISO start date, `Text`, `GroupName`, `IsSelected`). |
| `GET` | `/api/CalendarApi/GetTanuloOrarend` | **Verified** | `tanarId=-1`, `osztalyCsoportId=-1`, `tanuloId=-1`, `teremId=-1`, `kellCsengetesiRendMegjelenites=false`, `csakOrarendiOra=false`, `kellTanoranKivuliFoglalkozasok=false`, `kellTevekenysegek=false`, `kellTanevRendje=true`, `szuresTanevRendjeAlapjan=false`, `kellOraTemaTooltip=True`, `start=YYYY-MM-DD`, `end=YYYY-MM-DD`, `_` | JSON array of timetable events (lesson id, start/end ISO timestamps, subject, category, topic, period index, `oraType`, `isElmaradt`, substitution IDs, homework/exam flags, 3-line `title` with class/teacher/room). |
| `GET` | `/api/InformaciokTanorakApi/GetTanitasiOraGrid` | **Verified** | `sort=Datum-desc~OraSorsz-desc`, `page=1`, `pageSize=100`, `data={}`, `_` | Kendo Grid JSON (`Data[]`, `Total`) of logged lessons with exact `TargyNev`, `TanarNev`, `HelyNev`, `OsztCsopNev`, `OraSorsz`, `Tema`, `Datum`. |
| `GET` | `/Orarend/InformaciokOrarend/GetOraAdatok` | **Verified** | `Id`, `EventType`, `Date` (`YYYY. MM. DD. 0:00:00`), `_` | HTML detail card with teacher, substitute teacher, room, topic, exam mode/topic, absence status. |
| `GET` | `/Orarend/InformaciokOrarend/GetHaziFeladat_Tab` | **Verified** | `Id`, `EventType`, `Date`, `_` | HTML tab displaying homework details and hidden `TanarHaziFeladat_Id` for attachment lookup. |
| `POST` | `/Orarend/InformaciokOrarend/OrarendEvent` | **Verified** | Form data | HTML wrapper modal for timetable event tabs. |
| `POST` | `/Orarend/InformaciokTanorak/OpenTanitasiOraInfoPopUp` | **Verified** | Form data | HTML lesson info popup. |

---

## 5. Grades & Evaluations (`https://<institute>.e-kreta.hu`)

| Method | Path | Status | Query Parameters | Response |
|---|---|---|---|---|
| `GET` | `/TanuloErtekeles/Osztalyzatok` | **Verified** | None | HTML bootstrap page containing `tanuloId`, `oktatasiNevelesiFeladatId`, `isOsztalyAtlagMegjelenik`, `tanuloCsoportId`. |
| `GET` | `/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloGridTanuloView` | **Verified** | `data={"tanuloId":"...","oktatasiNevelesiFeladatId":"...","isOsztalyAtlagMegjelenik":"True","tanuloCsoportId":...}`, `_` | Kendo Grid JSON with one row per subject: `TantargyId`, `TantargyNev`, `Atlag`, `AtlagSzazalek`, `OsztalyAtlag`, `TantargyIsTanulmanyiAtlagbaNemSzamit`, monthly HTML cells (`Szeptember`..`Augusztus`, `I`, `II`), and JSON-encoded monthly weighted averages (`*_HaviAtlag`, `*_HaviSzazalekAtlag`). |
| `GET` | `/api/TanuloErtekelesByTanuloApi/GetTanuloErtekelesByTanuloDetailGridTanuloView` | **Verified** | `TantargyId`, `OktatasiNevelesiFeladatId`, `TanuloCsoportId`, `data={}`, `_` | Kendo Grid JSON of individual evaluations for a subject: `ID`, `Datum`, `RogzitesDatum`, `TipusId_DNAME`, `ErtekelesModId_DNAME`, `ErtekelesOsztalyzatId_DNAME`, `TanuloErtekelesText`, `ErtekelesTema`, `ErtekelesSzazalek`, `Suly` (weight in %, e.g. 50/100/200), `ErtekeloNyomtatasiNev`. |
| `POST` | `/TanuloErtekeles/TanuloErtekelesByTanulo/TanuloErtekelesByTanuloGridDetail` | **Verified** | `NamePrefix`, `OktatasiNevelesiFeladatId`, `TanuloCsoportId` | HTML Kendo sub-grid template for a subject row. |

---

## 6. Homework & Announced Exams (`https://<institute>.e-kreta.hu`)

| Method | Path | Status | Query Parameters | Response |
|---|---|---|---|---|
| `GET` | `/api/TanuloBejelentettSzamonkeresekApi/GetBejelentettSzamonkeresekGrid` | **Verified** | `sort=SzamonkeresDatuma-asc~Oraszam-asc`, `page=1`, `pageSize=100`, `data={"RegiSzamonkeresekElrejtese":true}`, `_` | Kendo Grid JSON of announced exams (`ID`, `SzamonkeresDatuma`, `HetNapjaNev`, `Oraszam`, `TanarNev`, `TargyNev`, `OsztalyNev`, `ErtekelesModNev`, `SzamonkeresMegnevezes`, `BejelentesDatuma`). |
| `GET` | `/api/TanuloHaziFeladatApi/GetTanulotHaziFeladatGrid` | **Partially Verified** | `sort=HaziFeladatHatarido-asc`, `page=1`, `pageSize=100`, `data={"RegiHaziFeladatokElrejtese":true}`, `_` | Kendo Grid JSON. Empty `Data: []` in capture; columns extracted from `/Tanulo/TanuloHaziFeladat`: `TantargyId`, `EventId`, `TantargyNev`, `TanarNeve`, `HaziFeladatSzoveg`, `HaziFeladatTenylegesRogzitesDatuma`, `HaziFeladatHatarido`. |
| `GET` | `/api/InformaciokOrarendApi/GetHFCsatolmanyokGridForHazi` | **Partially Verified** | `haziFeladatId`, `sort=FeltoltesDatum-asc`, `page=1`, `pageSize=100`, `data={}`, `_` | Kendo Grid JSON. Empty `Data: []` in capture; columns from `GetHaziFeladat_Tab`: `FajlNev`, `FajlMeretMB`, `FeltoltesDatum`. |

---

## 7. Attendance, Excuses & Notes (`https://<institute>.e-kreta.hu`)

| Method | Path | Status | Query Parameters | Response |
|---|---|---|---|---|
| `GET` | `/api/HianyzasokApi/GetHianyzasGrid` | **Verified** | `sort=MulasztasDatum-desc`, `page=1`, `pageSize=100`, `data={}`, `_` | Kendo Grid JSON of absences & delays (`ID`, `MulasztasDatum`, `RogzitesDatum`, `Oraszam`, `TanitasiOraKezdete`, `TanitasiOraVege`, `Targy`, `Tema`, `TanarNeve`, `MulasztasTipus_DNAME`, `Perc`, `Igazolt_BOOL`, `IgazolasTipus_DNAME`, `Megjegyzes`). |
| `GET` | `/api/InformaciokIgazolasokApi/GetIgazolasGrid` | **Partially Verified** | `sort=Kezdete-desc`, `page=1`, `pageSize=10`, `data={}`, `_` | Kendo Grid JSON. Empty `Data: []` in capture; columns from `/Hianyzas/InformaciokIgazolasok`: `Kezdete`, `Vege`, `IgazolasTipusa_DNAME`, `Megjegyzes`. |
| `GET` | `/api/FeljegyzesekApi/GetInformaciokFeljegyzesekGrid` | **Verified** | `sort=Datum-desc`, `data={}`, `_` | Kendo Grid JSON of teacher remarks/notes (`ID`, `Datum`, `KeszitesDatuma`, `Tipus`, `Tipus_DNAME`, `Tanar`, `Cim`, `Tartalom`, `TartalomWeb`, `Megjegyzes`). |
| `GET` | `/TanuloErtekeles/InformaciokFeljegyzesek/OpenFeljegyzesAdatok` | **Verified** | `feljegyzesId`, `tanuloId`, `_` | HTML note detail popup. |

---

## 8. Noticeboard, Institution & Student Extras (`https://<institute>.e-kreta.hu`)

| Method | Path | Status | Query Parameters | Response |
|---|---|---|---|---|
| `GET` | `/Intezmeny/Faliujsag/GetMoreEntries` | **Partially Verified** | `startindex=0`, `range=10`, `_` | JSON: `FaliujsagElemek[]`, `ItemCount`, `LegutobbiErtekelesek`, `LegutobbiMulasztasok`, `LegutobbiFeljegyzesek`, `LegutobbiBejelentettSzamonkeresek`. Empty array in capture; item template fields from HTML: `DatumEv`, `DatumHonap`, `DatumNap`, `EsemenyCime`, `KepEleresiUtja`, `Nev`. |
| `GET` | `/api/IntezmenyApi/GetIntezmenyMukodesiHelyGrid` | **Verified** | `page=1`, `pageSize=100`, `data={}`, `_` | Kendo Grid JSON of school locations (`Nev`, `Iranyitoszam`, `Varos`, `Telefon`, `Email`, `Szekhely_BOOL`). |
| `GET` | `/api/IntezmenyApi/GetIntezmenyFeladatEllatasiHelyGrid/{id}` | **Verified** | `page=1`, `pageSize=100`, `data={}`, `_` | Kendo Grid JSON of institutional task types (`OktatasiNevelesiFeladatTipus_DNAME`). |
| `GET` | `/api/TanuloKozossegiSzolgalataiApi/GetTanuloKozossegiSzolgalataiGrid` | **Partially Verified** | `sort=IntervallumKezdete-desc`, `data={}`, `_` | Kendo Grid JSON. Empty `Data: []` in capture; columns from HTML: `ID`, `IntervallumKezdete`, `IntervallumVege`, `TeljesitesiHelye`, `Oraszam`, `KozossegiSzolgalatTipusa_DNAME`, `Megjegyzes`, `RogzitesDatuma`. |
| `GET` | `/api/ComboBoxHelperApi/GetHetNapjaTipusList` | **Verified** | `filter[logic]=and`, `_` | JSON array of weekday lookup items (`Value`, `Text`). |
| `GET` | `/api/ComboBoxHelperApi/GetTanevekForBizonyitvanyok` | **Partially Verified** | `filter[logic]=and`, `_` | JSON array of available report-card years (empty `[]` in capture). |
| `POST` | `/Tanulo/SzakkepzesiJuttatasok/LoadTanuloOsztondijInfoPopup` | **Verified** | Form data | HTML vocational scholarship popup. |

---

## 9. eÜgyintézés BFF & Messages (`https://eugyintezes.e-kreta.hu`)

| Method | Path | Status | Request | Response |
|---|---|---|---|---|
| `GET` | `/api/bff/login?returnUrl=/uzenetek` | **Verified** | Query `returnUrl` | `302` to IDP PKCE authorize. |
| `GET` | `/api/signin-oidc` | **Verified** | Query `code`, `scope`, `state`, `session_state` | Sets `bff` cookie, `302` to `/uzenetek`. |
| `GET` | `/api/bff/user` | **Verified** | Header `X-CSRF: 1` | JSON array of OIDC claim objects (`{type, value, valueType}`). |
| `GET` | `/api/v1/status` | **Verified** | Cookie `bff` | JSON: `buildNumber`, `buildDateTime`, `enabledFeatures[]`, `idps[]`, `fileHandlers`, `environment`. |
| `GET` | `/api/v1/ugy/aktualisIntezmenyAdatok` | **Verified** | Header `X-CSRF: 1` | JSON institution metadata (`nev`, `omAzonosito`, `kretaIntezmenyAzonosito`, `tankeruletNeve`, `intezmenyCim`, `ertesitesiEmailCim`, `IsUzenetKezelesElerheto`). |
| `GET` | `/api/v1/intezmenyek/funkciojogosultsagok/sajat` | **Verified** | Header `X-CSRF: 1` | JSON array `[{funkcio, vanJogosultsag}]`. |
| `GET` | `/api/v1/intezmenyek/sajat/modulok` | **Verified** | Header `X-CSRF: 1` | JSON array of enabled module names (`["Ugy", "Uzenetek", ...]`). |
| `GET` | `/api/v1/rendszeruzenetek` | **Partially Verified** | Header `X-CSRF: 1` | JSON array of system announcements (`[]` in capture). |
| `POST` | `/api/v1/uzenet/postaladaelemek/beerkezett` | **Verified** | JSON: `{"pageNumber":1,"pageSize":20,"sortBy":"kuldesDatum","sortOrder":"desc"}` | Paginated JSON `{items[], sortBy, sortOrder, pageSize, pageNumber, totalPages, totalCount}`. |

---

## 10. Unavailable / Uncaptured Endpoints

The following endpoints were **not present** in the supplied captures and are explicitly marked **Unavailable**:
- KRÉTA Mobile API v3 (`https://<institute>.e-kreta.hu/ellenorzo/V3/...` and `https://idp.e-kreta.hu/connect/token` resource-owner password flow).
- Reading full message body (`GET eugyintezes.e-kreta.hu/api/v1/uzenet/postaladaelemek/{id}` — inferred pattern only, never captured).
- Sending/replying/deleting messages or marking messages read/unread.
- Submitting homework completion state back to KRÉTA (local client-side completion tracking is used instead).
- Downloading binary attachments from `files.e-kreta.hu` (referenced in `/api/v1/status`, not captured).
- Push notification registration.
