# KRÉTA HTTP Headers & Cookies Specification

## 1. Tenant Portal (`https://<institute>.e-kreta.hu`)

### Required Request Headers for JSON / AJAX Calls
| Header | Value | Notes |
|---|---|---|
| `X-Requested-With` | `XMLHttpRequest` | Required by ASP.NET MVC / Kendo Grid API endpoints to return JSON instead of HTML redirects. |
| `Accept` | `application/json, text/javascript, */*; q=0.01` | Standard accept header observed across `/api/*` endpoints. |
| `Content-Type` | `application/json; charset=UTF-8` | Required for `POST` JSON endpoints (`ChangeRole`, `GetLayoutInformation`, `EUgyUzenetekRecheck`, `GetIsFrissitesWarrning`). |
| `Referer` | `https://<institute>.e-kreta.hu/...` | Observed on all portal requests; should reference the tenant origin. |
| `Origin` | `https://<institute>.e-kreta.hu` | Observed on `POST` requests. |
| `User-Agent` | Standard browser/iOS WebKit UA | Observed with standard browser UA; no custom mobile `apiKey` header is used on the web portal. |

### Required Session Cookies
| Cookie | Attributes | Purpose |
|---|---|---|
| `kreta.application` | `HttpOnly`, `Secure`, `SameSite` | Primary authenticated session cookie (includes selected role). |
| `_lbid_int` | `Secure`, `Domain` | Load-balancer stickiness cookie. |
| `__RequestVerificationToken` | `HttpOnly`, `Secure` | Anti-forgery token for HTML form POSTs. |
| `DisplayedPopups` | `HttpOnly`, `Secure` | Tracks dismissed dashboard popups. |

## 2. eÜgyintézés BFF (`https://eugyintezes.e-kreta.hu`)

### Required Request Headers
| Header | Value | Notes |
|---|---|---|
| `X-CSRF` | `1` | **Mandatory** Duende BFF anti-CSRF header on all `/api/bff/*` and `/api/v1/*` requests (except unauthenticated `/api/v1/status`). |
| `Accept` | `application/json, text/plain, */*` | JSON accept header. |
| `Content-Type` | `application/json` | Required for `POST` endpoints (e.g., inbox query). |
| `Origin` / `Referer` | `https://eugyintezes.e-kreta.hu` | Standard same-origin headers. |

### Required Session Cookies
| Cookie | Attributes | Purpose |
|---|---|---|
| `bff` | `HttpOnly`, `Secure`, `SameSite` | Authenticated Duende BFF session cookie. |
| `TS013ca790`, `TS01669fd8` | `HttpOnly`, `Secure` | WAF/load-balancer session cookies set automatically during OIDC login. |

## 3. Identity Provider (`https://idp.e-kreta.hu`)

- `idp.antiforgery` & `idp.session`: CSRF and OIDC flow state cookies during `/Account/Login`.
- `idp.application`, `idp.check-session`, `idp.rememberbrowser`: SSO session cookies enabling silent sign-in to `eugyintezes.e-kreta.hu`.
- No `Authorization: Bearer` header is sent directly from the browser to `<institute>.e-kreta.hu` or `eugyintezes.e-kreta.hu`; bearer tokens are managed server-side inside the ASP.NET / Duende BFF session cookies.

## 4. Security Logging Rules

- **Never** log `Cookie`, `Set-Cookie`, `Authorization`, `__RequestVerificationToken`, `code`, or `Password` values in application logs, crash reports, or test reports.
