# Development Guide

This guide explains how to extend, test, sign, and maintain **KRÉTA Student** cleanly.

## 1. Repository Layout

- `api-docs/` — Source of truth for verified KRÉTA endpoints, schemas, headers, and limitations.
- `api-tester/` — Standalone Python 3 development harness with synthetic fixtures, schema drift validation, and mock server. Never import or bundle anything from `api-tester/` into the iOS app.
- `KretaStudent/` — iOS application source code (`App/`), unit tests (`Tests/`), and `project.yml` (XcodeGen manifest).
- `.github/workflows/` — CI pipelines for PR validation, `main` branch unsigned builds, and manual builds.

## 2. Adding a New Feature or Endpoint

1. **Verify the API first:** Document the real HTTP method, path, headers, query parameters, and nullable fields in `api-docs/`.
2. **Add a sanitized fixture & schema check:** Add an anonymized JSON fixture to `api-tester/fixtures/`, register its schema in `api-tester/kreta_tester/schemas.py`, and add a test in `api-tester/tests/test_verified_endpoints.py`.
3. **Add defensive Swift `Codable` models:** Always decode optional fields with `decodeIfPresent` and sensible fallbacks so missing or null fields never crash the app.
4. **Expose via `KretaEndpoint` & `KretaDataProvider`:** Add the typed endpoint to `KretaEndpoint.swift` and implement both `LiveKretaDataProvider` and `DemoKretaDataProvider`.
5. **Localize every UI string:** Add matching keys to both `App/Localization/Resources/hu.lproj/Localizable.strings` and `App/Localization/Resources/en.lproj/Localizable.strings`.
6. **Add XCTest coverage:** Test JSON decoding (including missing fields and empty collections), business logic, and ViewModel behavior in `KretaStudent/Tests/`.

## 3. Git Branching & PR Workflow

- `main` must always remain green and releasable.
- Never force-push `main` or merge failing checks.
- For every feature or bug fix after the initial release:
  1. Create a branch (`feat/<name>` or `fix/<name>`).
  2. Commit sanitized changes (never commit captures, `.env`, cookies, or signing certificates).
  3. Open a pull request against `main` with a clear summary and test checklist.
  4. Wait for both **Python API Validation Suite** and **iOS Tests & Unsigned Build Check** to pass before merging.

## 4. Configuring Local Code Signing (Optional, Local Only)

The repository intentionally keeps `CODE_SIGN_STYLE: Manual` and empty team/identity fields so GitHub Actions builds unsigned artifacts cleanly without certificates.

To run on a personal physical iPhone from Xcode:
1. Run `xcodegen generate` inside `KretaStudent/`.
2. Open `KretaStudent.xcodeproj`.
3. Under **KretaStudent target → Signing & Capabilities**, check **Automatically manage signing** and pick your Apple ID team.
4. Do **not** commit personal `DEVELOPMENT_TEAM` IDs, `.mobileprovision` files, or `.p12` certificates.

## 5. Google Classroom OAuth (`extrafeatures` Branch)

On the `extrafeatures` branch, `GoogleClassroomAuthenticator.swift` implements Bring-Your-Own **Google Cloud iOS Client ID** OAuth 2.0 with PKCE (`S256`) and `ASWebAuthenticationSession`:
- No `client_secret` or hardcoded `Info.plist` URL scheme is required — the reversed Client ID scheme (`com.googleusercontent.apps.<prefix>`) is derived dynamically at runtime.
- Tokens (`googleClientId`, `classroomCredential`, `refreshToken`, `accessTokenExpiresAt`) and optional `geminiApiKey` are stored strictly in Apple Keychain (`ClassroomCredentialsStore`) and refreshed proactively when within 60 seconds of expiry or on HTTP 401.
