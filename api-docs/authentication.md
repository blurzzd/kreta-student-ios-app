# KRÉTA Web Portal Authentication & Session Lifecycle

> **Verification Basis:** Observed directly in captured browser sessions against the KRÉTA Web Portal (`intezmenykereso.e-kreta.hu`, `idp.e-kreta.hu`, `<institute>.e-kreta.hu`, and `eugyintezes.e-kreta.hu`).
> **Important Integration Restriction:** The observed endpoints belong to the official KRÉTA Web Portal and eÜgyintézés BFF (cookie-based OIDC sessions), not an officially published third-party public API. No unofficial mobile-API token endpoints (`kretamobile.e-kreta.hu` or `/ellenorzo/V3/...`) were observed in the supplied captures. Any client integrating with these endpoints must use authorized user sign-in via the official Identity Provider without bypassing authentication, MFA, anti-forgery controls, or TLS verification.

## 1. Participating Hosts

| Host | Role |
|---|---|
| `https://intezmenykereso.e-kreta.hu` | Public institution directory & institute redirector |
| `https://idp.e-kreta.hu` | Central OpenID Connect Identity Provider (IdentityServer) |
| `https://<institute>.e-kreta.hu` | Tenant-specific KRÉTA Web Portal (e.g., `<institute-code>.e-kreta.hu`) |
| `https://eugyintezes.e-kreta.hu` | eÜgyintézés (e-Administration & Messages) Backend-for-Frontend (BFF) |

## 2. Step-by-Step Authentication Flow (Verified)

### Phase A: Institution Discovery
1. **Search Institution:**
   - `GET https://intezmenykereso.e-kreta.hu/instituteSelector/{query}?showOnlyLive=true`
   - Returns `200 OK` (`text/html`) with `<li ><a href="#" class="dropdown-item" data-val="{instituteCode}">{DisplayName} ({instituteCode} - {OM})</a></li>`.
2. **Optional Redirect Helper:**
   - `POST https://intezmenykereso.e-kreta.hu/account/redirecttoinstitute`
   - Body (`application/x-www-form-urlencoded`): `InstituteCode=<code >&__RequestVerificationToken=<token>`
   - Returns `302 Found` → `Location: https://<institute>.e-kreta.hu`.

### Phase B: Tenant Portal OIDC Authorization Code Flow (`client_id=kreta-web`)
1. **Initiate Login:**
   - `GET https://<institute>.e-kreta.hu/`
   - Sets cookies:
     - `_lbid_int` (load balancer affinity, `domain`, `secure`, `path`)
     - `OpenIdConnect.nonce.<base64>` (`HttpOnly`, `Secure`, `SameSite`)
   - Returns `302 Found` → `Location: https://idp.e-kreta.hu/connect/authorize?client_id=kreta-web&response_type=code&scope=openid...&state=...&response_mode=form_post&nonce=...&institute_code=<institute>&institute_data=...&prompt=...&redirect_uri=https://<institute>.e-kreta.hu/&x-client-SKU=...&x-client-ver=...`
2. **IDP Authorize Redirect to Login Form:**
   - `GET https://idp.e-kreta.hu/connect/authorize?...`
   - Returns `302 Found` → `Location: https://idp.e-kreta.hu/Account/Login?ReturnUrl=...`
3. **Render Login Page:**
   - `GET https://idp.e-kreta.hu/Account/Login?ReturnUrl=...`
   - Sets cookies: `idp.antiforgery`, `idp.session`, `TS0193f536` (F5 BIG-IP ASM/WAF cookie).
   - HTML contains hidden `__RequestVerificationToken` and `ReturnUrl`.
4. **Pre-submit Whitespace Validation (Optional AJAX helper):**
   - `POST https://idp.e-kreta.hu/account/checkpasswordforwhitespaces`
   - Body (`application/json`): `{ "password": "...", "username": null, "redirectUri": null, "token": null }`
   - Response (`200 OK`, `application/json`): `{ "warnings": [], "hasWarning": false, "succeeded": true, "errors": [] }`
5. **Submit Credentials:**
   - `POST https://idp.e-kreta.hu/account/login`
   - Body (`application/x-www-form-urlencoded`): `ReturnUrl`, `IsTemporaryLogin`, `InstituteCode`, `UserName`, `Password`, `loginType`, `__RequestVerificationToken`.
   - Sets IDP SSO cookies: `idp.application`, `idp.check-session`, `idp.rememberbrowser`.
   - Returns `302 Found` → `/connect/authorize/callback?...&suppressed_prompt=...`
6. **OIDC Callback Form Post:**
   - `GET https://idp.e-kreta.hu/connect/authorize/callback?...`
   - Returns `200 OK` (`text/html`) containing an auto-submitting `<form method="post" action="https://<institute>.e-kreta.hu/">` with fields `code`, `scope`, `state`, `session_state`.
7. **Complete Tenant Session:**
   - `POST https://<institute>.e-kreta.hu/`
   - Body (`application/x-www-form-urlencoded`): `code`, `scope`, `state`, `session_state`.
   - Sets tenant session cookie: **`kreta.application`** (`HttpOnly`, `Secure`, `SameSite`) and `DisplayedPopups`.
   - Returns `302 Found` → `Location: /`.

### Phase C: Role Selection (`BelepesKezelo`)
1. `GET https://<institute>.e-kreta.hu/` → `302 Found` → `/Adminisztracio/BelepesKezelo`
2. `GET https://<institute>.e-kreta.hu/Adminisztracio/BelepesKezelo` → `200 OK` (`text/html`) listing available user roles (e.g., `Ellenorzo` for student/guardian electronic gradebook).
3. `POST https://<institute>.e-kreta.hu/Adminisztracio/SzerepkorValaszto/ChangeRole`
   - Body (`application/json`): `{ "Role": "Ellenorzo" }`
   - Refreshes `kreta.application` cookie with the active role context.
   - Response (`200 OK`, `application/json`): `{ "Url": "/Intezmeny/Faliujsag", "Success": true }`

### Phase D: eÜgyintézés BFF Single Sign-On (`client_id=kreta-eugyintezes-js-web`)
Once `idp.application` is active on `idp.e-kreta.hu`, navigating to messages triggers an OIDC Authorization Code + PKCE (`S256`) flow for the eÜgyintézés BFF:
1. `GET https://<institute>.e-kreta.hu/Home/Uzenetek` → `302` → `https://eugyintezes.e-kreta.hu/kreta/uzenetek`
2. `GET https://eugyintezes.e-kreta.hu/api/bff/login?returnUrl=/uzenetek`
   - Sets `.AspNetCore.OpenIdConnect.Nonce.*` and `.AspNetCore.Correlation.*` cookies.
   - Returns `302` → `https://idp.e-kreta.hu/connect/authorize?client_id=kreta-eugyintezes-js-web&response_type=code&code_challenge=...&code_challenge_method=S256&...`
3. IDP silently issues authorization code via existing `idp.application` SSO cookie → `302` → `https://eugyintezes.e-kreta.hu/api/signin-oidc?code=...&scope=...&state=...&session_state=...`
4. `GET https://eugyintezes.e-kreta.hu/api/signin-oidc?...` sets the **`bff`** (`HttpOnly`, `Secure`, `SameSite`) session cookie and redirects `302` → `https://eugyintezes.e-kreta.hu/uzenetek`.
5. Authenticated BFF API calls require the `bff` cookie and header `X-CSRF: 1`.
6. User claims can be queried via `GET https://eugyintezes.e-kreta.hu/api/bff/user` (includes `bff:session_expires_in` and `bff:logout_url`).

## 3. Session Expiration & Keep-Alive Behavior

| Mechanism | Observed Behavior |
|---|---|
| Tenant portal timeout | `POST https://<institute>.e-kreta.hu/Layout/GetRemainingTime` returns remaining session seconds as plain text (`2700` = 45 minutes). Each authenticated page/API call slides the session window. |
| eÜgyintézés BFF session | `GET /api/bff/user` exposes `bff:session_expires_in` claim and `bff:logout_url`. |
| Unread messages polling | `POST /Home/EUgyUzenetekRecheck` returns `{"cnt": 0, "frequencyRate": 180000}` (poll every 3 minutes). |
| Maintenance check polling | `POST /Home/GetIsFrissitesWarrning` returns `{"isFrissites": false, "duration": 0, "frequencyRate": 180000}`. |
| Token refresh | No OAuth2 `refresh_token` grant was observed because both portals use server-side session cookies (`kreta.application` and `bff`) with sliding expiration; when a session expires, re-authentication through `idp.e-kreta.hu` is required. |

## 4. Recommended Native iOS Authentication Architecture

- Perform interactive sign-in inside an in-app `WKWebView` pointed at `https://<institute>.e-kreta.hu/` so the user interacts directly with the official `idp.e-kreta.hu` login form (supporting MFA, password autofill, and WAF cookies without credential scraping).
- After login completes (redirect to `https://<institute>.e-kreta.hu/Intezmeny/Faliujsag` or `/Adminisztracio/BelepesKezelo`), synchronize the authorized `HTTPCookie` values into a Keychain-backed session store and attach them to the native `URLSession` API client.
- Never persist raw passwords in plaintext or log cookies/tokens.
