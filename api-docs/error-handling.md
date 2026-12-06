# KRÉTA Error Handling & Resilience Specification

## 1. Observed Status Codes & Auth Redirection Behavior

In the captured session, all authenticated requests succeeded with `200 OK` and authentication transitions used `302 Found`. Because both the tenant portal and eÜgyintézés BFF use cookie-based OIDC sessions, clients must handle the following failure modes explicitly:

| Condition | Expected HTTP Response | Client Handling |
|---|---|---|
| Expired `kreta.application` session | `302 Found` → `https://idp.e-kreta.hu/connect/authorize...` OR `401 Unauthorized` (when `X-Requested-With: XMLHttpRequest` is set) | Detect `401` OR redirect to `idp.e-kreta.hu` / HTML response where JSON was expected; mark session expired and prompt re-authentication. |
| Missing `X-CSRF: 1` on eÜgyintézés BFF | `401 Unauthorized` / `403 Forbidden` | Always inject `X-CSRF: 1` in the BFF networking interceptor. |
| Expired `bff` session on eÜgyintézés | `401 Unauthorized` or `302` to `/api/bff/login` | Re-run BFF OIDC SSO handshake if IDP session is still alive, otherwise prompt sign-in. |
| Kendo Grid application error | `200 OK` with `"Errors": { ... }` or non-null `"Errors"` field | Inspect `Errors != nil` on every `KendoGridResponse<T>` and surface a localized error message. |
| Planned maintenance window | `POST /Home/GetIsFrissitesWarrning` returns `{"isFrissites": true, "duration": <min>}` | Display a non-blocking localized maintenance banner. |
| Role not selected (`BelepesKezelo`) | `302 Found` → `/Adminisztracio/BelepesKezelo` | Automatically invoke `POST /Adminisztracio/SzerepkorValaszto/ChangeRole` with `{"Role": "Ellenorzo"}` or prompt role selection. |
| Network / TLS / Timeout | `URLError` (`.notConnectedToInternet`, `.timedOut`, `.cancelled`) | Respect task cancellation silently; apply bounded exponential backoff retry for idempotent `GET` requests (max 2 retries on transient timeouts / `5xx`); fall back to cached data when offline. |

## 2. Defensive Decoding Rules

Observed API quirks that must be handled gracefully without crashing:
1. **Nullable fields:** Nearly every field in `GetTanuloOrarend`, `GetTanuloErtekelesByTanuloGridTanuloView`, `GetTanuloErtekelesByTanuloDetailGridTanuloView`, and `GetHianyzasGrid` can be `null` depending on whether a lesson is planned vs logged, or whether an evaluation is numeric vs percentage vs textual.
2. **Inconsistent ID types:** `GetBejelentettSzamonkeresekGrid` returns `"ID"` as a JSON `String` (`"12345"`), whereas most other grids return `"ID"` as a JSON `Int`.
3. **Variable ISO fractional seconds:** Timestamps appear with 0, 2, or 3 decimal places (`.33`, `.317`, or none). Use a custom multi-format ISO date decoder.
4. **Empty `Total` with non-empty `Data`:** Grade endpoints return `"Total": 0` alongside populated `"Data"`. Never short-circuit on `Total == 0`.
5. **HTML-encoded entities in strings:** Legacy endpoints may return HTML snippets or entities (e.g., `TartalomWeb`, `TooltipMsg`, `Szeptember` cell HTML, `instituteSelector` items). Decode HTML entities safely before displaying in SwiftUI.
6. **Missing optional endpoints:** Features whose endpoints returned empty collections (`GetTanulotHaziFeladatGrid`, `GetIgazolasGrid`, `GetMoreEntries`) or uncaptured capabilities must display clean localized empty states rather than errors.
