# KRÉTA Data Models & Relationships

All schemas below are derived directly from captured JSON responses (or marked *Inferred from HTML Kendo schema* where the captured array was empty). Every optional field observed as `null` or potentially absent must be decoded safely (`Optional` in Swift) so the iOS app never crashes on missing fields.

## 1. Common Wrappers & Formats

### Kendo Grid Response Envelope (`KendoGridResponse<T>`)
Used by nearly all `<institute>.e-kreta.hu/api/...` endpoints:
```json
{
  "Data": [ ... ],
  "Total": 8,
  "AggregateResults": null,
  "Errors": null
}
```
> **Quirk observed:** On `GetTanuloErtekelesByTanuloGridTanuloView` and `GetTanuloErtekelesByTanuloDetailGridTanuloView`, `Total` may be `0` even when `Data` contains items (`Data.count > 0`). Always rely on `Data.count` when `Total == 0`.

### Pagination Conventions
- **Kendo Grid APIs (`<institute>.e-kreta.hu`):** Query parameters `page` (1-indexed), `pageSize` (default `100` or `10`), `sort` (tilde-delimited `Field-asc~OtherField-desc`), `data` (URL-encoded JSON filter object, e.g. `{}` or `{"RegiSzamonkeresekElrejtese":true}`), `_` (Unix epoch milliseconds cache-buster).
- **Faliújság (`GetMoreEntries`):** Offset pagination with `startindex` (0-indexed) and `range` (`10`).
- **eÜgyintézés BFF (`POST /api/v1/uzenet/postaladaelemek/beerkezett`):** JSON body `{ "pageNumber": 1, "pageSize": 20, "sortBy": "...", "sortOrder": "desc" }` returning `{ items, pageNumber, pageSize, totalPages, totalCount }`.

### Date & Time Formats
- **ISO-8601 Local (no timezone suffix):** `yyyy-MM-dd'T'HH:mm:ss` and `yyyy-MM-dd'T'HH:mm:ss.SSS` (e.g., `2026-11-30T12:35:00`, `2026-12-03T13:19:38.317`, `2026-12-03T13:19:38.33`). Note variable fractional seconds (0, 2, or 3 digits). All timestamps are in `Europe/Budapest` local time.
- **Date Query Parameters:** `YYYY-MM-DD` (e.g., `start=2026-11-30&end=2026-12-05`).
- **Legacy HTML Endpoint Date Parameter (`GetOraAdatok`):** Hungarian format `YYYY. MM. DD. 0:00:00`.

### Boolean Conventions
Legacy Oracle-backed KRÉTA Kendo endpoints often expose paired string/bool fields:
- `Igazolt`: `"I"` / `"N"` paired with `Igazolt_BOOL`: `true` / `false` and `Igazolt_BNAME`: `"Igen"` / `"Nem"`.

---

## 2. Timetable Event (`GetTanuloOrarend` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `id` | `Int` | No | Unique lesson/event ID |
| `datum` | `String` (ISO) | No | Lesson date (`T00:00:00`) |
| `start` | `String` (ISO) | No | Start date-time |
| `end` | `String` (ISO) | No | End date-time |
| `hanyadikora` | `Int?` | Yes | Period number (1, 2, 3, ...) |
| `oraszam` | `String?` | Yes | Formatted period label (e.g., `"6. óra"`) |
| `oraType` | `Int` | No | `1` = scheduled future lesson, `2` = logged/held lesson, `6` = cancelled/omitted lesson |
| `Tantargy` | `String?` | Yes | Subject display name |
| `TantargyKategoria` | `String?` | Yes | Subject category |
| `TantargyKategoriaId` | `Int?` | Yes | Category ID |
| `Tema` | `String?` | Yes | Lesson topic (may be `""` or `null` for unlogged future lessons) |
| `title` | `String?` | Yes | 3-line display block: Line 1 = `Subject-Class/Group`, Line 2 = `Teacher`, Line 3 = `(Room)` |
| `hetirend` | `String?` | Yes | Recurrence label (e.g., `"Minden héten"`) |
| `isElmaradt` | `Bool` | No | `true` if lesson was cancelled |
| `Torolt` | `Bool` | No | `true` if deleted |
| `helyettesitesId` | `Int?` | Yes | Non-null when substituted |
| `helyettesitoId` | `Int?` | Yes | Substitute teacher ID |
| `hasHaziFeladat` | `Bool` | No | Whether homework is attached |
| `IsHaziFeladatKesz` | `Bool` | No | Homework completion flag |
| `IsHaziFeladatLejart` | `Bool` | No | Homework overdue flag |
| `hasBejelentettSzamonkeres` | `Bool` | No | Whether an announced exam is attached |
| `BejelentettSzamonkeresIdList` | `[Int]` | No | IDs of attached announced exams |
| `OnlineOra` / `IsDigitalisOra` | `Bool` | No | Online / digital lesson indicators |
| `color` / `colorRightLine` | `String?` | Yes | Hex color strings (e.g. `"#397AC1"`) |
| `TooltipMsg` | `String?` | Yes | Optional HTML tooltip |

---

## 3. Logged Lesson (`GetTanitasiOraGrid` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `ID` | `Int` | No | Matches `GetTanuloOrarend.id` |
| `Datum` | `String` (ISO) | No | Lesson date |
| `OraSorsz` | `Int` | No | Period number |
| `Targy` / `TargyNev` | `Int` / `String` | No | Subject ID and name |
| `Tanar` / `TanarNev` | `Int` / `String` | No | Teacher ID and name |
| `Hely` / `HelyNev` | `Int?` / `String?` | Yes | Classroom ID and name |
| `OsztCsop` / `OsztCsopNev` | `Int?` / `String?` | Yes | Class/group ID and label |
| `Tema` | `String?` | Yes | Lesson topic |
| `HetNapja` / `HetNapja_DNAME` | `Int` / `String` | No | Weekday ID & name |
| `Evfolyam` / `Evfolyam_DNAME` | `Int?` / `String?` | Yes | Grade level |

---

## 4. Subject Grade Summary (`GetTanuloErtekelesByTanuloGridTanuloView` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `ID` | `Int` | No | Row ID |
| `TanuloId` | `Int` | No | Student ID |
| `TantargyId` | `Int` | No | Subject ID (foreign key to detail grid) |
| `TantargyNev` | `String` | No | Subject name |
| `Atlag` | `Double?` | Yes | Student weighted grade average (1.00–5.00), `null` if no grades |
| `AtlagSzazalek` | `Double?` | Yes | Percentage average (`0.62` = 62%), `null` if none |
| `OsztalyAtlag` | `Double?` | Yes | Class average for comparison |
| `IsJegyekAtlagaMegjelenik` | `Bool` | No | School setting controlling average visibility |
| `TantargyIsTanulmanyiAtlagbaNemSzamit` | `Bool` | No | `true` if excluded from GPA (e.g., conduct/effort) |
| `Szeptember`..`Augusztus`, `I`, `II` | `String?` | Yes | HTML `<span>` fragments with `data-*` attributes per grade |
| `*_HaviAtlag` | `String?` | Yes | JSON-encoded string: `{"haviAtlagErtekek":[{"ertekeles":4,"suly":200}]}` |

---

## 5. Individual Evaluation (`GetTanuloErtekelesByTanuloDetailGridTanuloView` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `ID` | `Int` | No | Evaluation ID |
| `TanuloId` | `Int` | No | Student ID |
| `Datum` | `String` (ISO) | No | Evaluation date |
| `RogzitesDatum` | `String` (ISO) | No | Recording timestamp |
| `UtolsoMentesDatum` | `String?` | Yes | Last modification timestamp |
| `TipusId` / `TipusId_DNAME` | `Int` / `String` | No | Evaluation type (e.g. `1518` = `"Évközi jegy/értékelés"`) |
| `ErtekelesModId` / `ErtekelesModId_DNAME` | `Int?` / `String?` | Yes | Mode (e.g. `"Órai munka"`, `"Témazáró dolgozat"`) |
| `ErtekelesOsztalyzatId` / `ErtekelesOsztalyzatId_DNAME` | `Int?` / `String?` | Yes | Grade label (e.g. `"Jeles(5)"`, `"Jó(4)"`) |
| `TanuloErtekelesText` | `String?` | Yes | Unified display text (grade, percentage, or textual evaluation) |
| `ErtekelesSzazalek` | `Double?` | Yes | Optional percentage score |
| `ErtekelesTema` | `String?` | Yes | Topic/description of evaluation |
| `Suly` | `Int?` | Yes | Weight in percent (`50`, `100`, `200`, `400`) |
| `ErtekeloNyomtatasiNev` | `String?` | Yes | Evaluating teacher name |
| `TantargyKategoriaId` | `Int?` | Yes | Subject category ID |
| `IsMagatartasSzorgalom_BOOL` | `Bool` | No | Whether conduct/diligence evaluation |
| `Torolt_BOOL` | `Bool` | No | Soft-delete flag |

---

## 6. Announced Exam (`GetBejelentettSzamonkeresekGrid` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `ID` | `String` | No | Exam ID (returned as string in JSON!) |
| `SzamonkeresDatuma` | `String` (ISO) | No | Exam date |
| `BejelentesDatuma` | `String` (ISO) | No | Date announced |
| `HetNapjaNev` / `HetNapjaId` | `String` / `Int` | No | Weekday |
| `Oraszam` | `Int?` | Yes | Period number |
| `TargyNev` | `String` | No | Subject name |
| `TanarNev` | `String` | No | Teacher name |
| `OsztalyNev` | `String?` | Yes | Class/group name |
| `ErtekelesModNev` | `String?` | Yes | Assessment mode (e.g. `"Témazáró dolgozat"`) |
| `SzamonkeresMegnevezes` | `String?` | Yes | Exam topic/title |

---

## 7. Homework Item (`GetTanulotHaziFeladatGrid` item) — Partially Verified

Envelope is verified; item keys are derived from the Kendo Grid column specification in `/Tanulo/TanuloHaziFeladat`:
- `TantargyId` (`Int?`)
- `EventId` (`Int?`) — links to `GetTanuloOrarend.id`
- `TantargyNev` (`String?`)
- `TanarNeve` (`String?`)
- `HaziFeladatSzoveg` (`String?`)
- `HaziFeladatTenylegesRogzitesDatuma` (`String?` ISO)
- `HaziFeladatHatarido` (`String?` ISO)

---

## 8. Absence / Delay (`GetHianyzasGrid` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `ID` | `Int` | No | Absence ID |
| `MulasztasDatum` | `String` (ISO) | No | Date of absence |
| `RogzitesDatum` | `String` (ISO) | No | Recorded timestamp |
| `TanitasiOraId` | `Int?` | Yes | Foreign key to lesson ID |
| `Oraszam` | `Int?` | Yes | Period number |
| `TanitasiOraKezdete` / `TanitasiOraVege` | `String?` (ISO) | Yes | Lesson start/end |
| `TantargyId` / `Targy` | `Int?` / `String?` | Yes | Subject ID and name |
| `Tema` | `String?` | Yes | Lesson topic |
| `TanarNeve` | `String?` | Yes | Teacher name |
| `MulasztasTipus` / `MulasztasTipus_DNAME` | `Int` / `String` | No | Type (`Hiányzás` vs `Késés`) |
| `Perc` | `Int?` | Yes | Minutes late (for delays; `null` for full absence) |
| `Igazolt_BOOL` / `Igazolt_BNAME` | `Bool` / `String` | No | Excused status |
| `IgazolasTipus_DNAME` | `String?` | Yes | Excuse category (e.g. `"Orvosi igazolás"`, `"Szülői igazolás"`) |
| `Megjegyzes` | `String?` | Yes | Optional comment |

---

## 9. Teacher Note / Remark (`GetInformaciokFeljegyzesekGrid` item) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `ID` | `Int` | No | Note ID |
| `Datum` / `KeszitesDatuma` | `String` (ISO) | No | Note date and creation timestamp |
| `Tipus` / `Tipus_DNAME` | `Int` / `String` | No | Remark category (e.g., commendation, warning, general note) |
| `Tanar` / `TanarElotagNelkul` | `String?` | Yes | Author teacher name |
| `Cim` | `String?` | Yes | Note title |
| `Tartalom` / `TartalomWeb` | `String?` | Yes | Plain text and HTML-formatted body |
| `Megjegyzes` | `String?` | Yes | Optional extra note |

---

## 10. Inbox Message (`POST eugyintezes.e-kreta.hu/api/v1/uzenet/postaladaelemek/beerkezett`) — Verified

| Field | Type | Nullable | Meaning |
|---|---|---|---|
| `azonosito` | `Int` | No | Mailbox item ID |
| `uzenetAzonosito` | `Int` | No | Underlying message ID |
| `uzenetKuldesDatum` | `String` (ISO) | No | Sent timestamp |
| `uzenetFeladoNev` | `String` | No | Sender display name |
| `uzenetFeladoTitulus` | `String?` | Yes | Sender role/title |
| `uzenetTargy` | `String` | No | Message subject |
| `hasCsatolmany` | `Bool` | No | Attachment indicator |
| `isElolvasva` | `Bool` | No | Read status |

---

## 11. Entity Relationships

```
Institution (kretaIntezmenyAzonosito / omAzonosito)
 └── Student (tanuloId, oktatasiNevelesiFeladatId, tanuloCsoportId)
      ├── Timetable Lessons (GetTanuloOrarend.id == GetTanitasiOraGrid.ID)
      │    ├── Homework (EventId -> Lesson.id, haziFeladatId -> Attachments)
      │    ├── Announced Exams (BejelentettSzamonkeresIdList -> Exam.ID)
      │    └── Absences (TanitasiOraId -> Lesson.id)
      ├── Subject Summaries (TantargyId)
      │    └── Detailed Evaluations (TantargyId + OktatasiNevelesiFeladatId + TanuloCsoportId)
      ├── Notes / Remarks (TanuloId)
      ├── Noticeboard Entries (FaliujsagElemek)
      └── eÜgyintézés Inbox Messages (bff session via IDP SSO)
```
