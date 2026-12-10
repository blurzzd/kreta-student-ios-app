# KRÉTA Student — Native iOS Application

A modern, native SwiftUI iOS student companion app for Hungary's KRÉTA school administration system, built around verified KRÉTA Web Portal and eÜgyintézés BFF endpoints.

> **Disclaimer:** This is an independent, unofficial open-source client. It is not affiliated with or endorsed by the operators of the KRÉTA system. Do not assume unofficial API access is permitted for App Store or commercial distribution; review institutional and KRÉTA terms before production deployment.

---

## Features

- **Student Dashboard (`Áttekintés` / `Overview`)**: Adaptive home view highlighting the current or next lesson with live progress, today's schedule, recent grades, upcoming homework & announced exams, attendance summary, and latest teacher notes.
- **Timetable (`Órarend` / `Timetable`)**: Daily and weekly views with current-lesson highlighting, subject/teacher/classroom metadata, lesson topics, cancellation & substitution pills, homework/exam badges, and native detail sheets.
- **Grades & Trends (`Jegyek` / `Grades`)**: Overall weighted academic average (excluding non-GPA subjects), Swift Charts cumulative average trend graph, subject-grouped overview with class average comparisons, and per-subject evaluation history with weights (`Suly`), modes, and teachers. Never invents grades or averages.
- **Homework & Announced Exams (`Feladatok` / `Tasks`)**: Segmented view for assignments (with on-device completion checkmarks) and announced exams (`Számonkérések`) sorted by deadline.
- **Attendance (`Mulasztások` / `Attendance`)**: Excused vs. unexcused absence counts, total tardiness minutes, and filterable attendance history.
- **Announcements & Inbox (`Közlemények` / `Announcements`)**: Teacher notes/remarks (`Feljegyzések`), school noticeboard (`Faliújság`), and eÜgyintézés inbox preview (`Üzenetek`).
- **Profile & Settings**: Student and institution metadata, session timer, appearance preference (System / Light / Dark), privacy notice, and instant **Hungarian / English** language switching without restarting.
- **Built-in Demo Mode**: Explore every screen immediately with sanitized synthetic data without signing into a real account.

---

## Supported Languages

- **Hungarian (`hu`)** — default fallback language when the device language is unsupported.
- **English (`en`)**
- Automatically detects the device preferred language on first launch.
- Instant manual override in **Settings → App Language** (and on the Login screen) with persistence via `UserDefaults`.

---

## Architecture

The project uses a clean modular MVVM architecture written in **Swift**, **SwiftUI**, **Async/Await**, **Codable**, and **URLSession**:

```text
KretaStudent/
├── project.yml                  # XcodeGen project specification (iOS 17+)
├── App/
│   ├── KretaStudentApp.swift    # App entry point, TabView, root environment
│   ├── Core/                    # AppState, DateParsing, GradeCalculator, HTMLUtilities, ResponseCache, Theme
│   ├── Localization/            # AppLanguage, LocalizationManager, hu.lproj & en.lproj
│   ├── Authentication/          # KeychainStore, SessionModels, WebOIDCLoginView, LoginView
│   ├── Networking/              # KretaAPIClient, KretaEndpoint, KretaError, KretaDataProvider
│   ├── Models/                  # Defensive Codable models for all verified KRÉTA payloads
│   ├── Components/              # Reusable native SwiftUI components
│   ├── Features/                # Dashboard, Timetable, Grades, Homework, Attendance, Announcements, Profile, Settings
│   └── Resources/               # Assets.xcassets (AccentColor, AppIcon)
└── Tests/                       # XCTest unit test suite
api-docs/                        # Complete reverse-engineered API specification
api-tester/                      # Standalone Python API testing & schema validation toolkit
```

---

## API Integration Status

Full endpoint documentation lives in [`api-docs/`](api-docs/):

- [`api-docs/authentication.md`](api-docs/authentication.md) — OIDC flow (`idp.e-kreta.hu`, `kreta-web`, eÜgyintézés PKCE BFF) & session lifecycle
- [`api-docs/endpoints.md`](api-docs/endpoints.md) — Verified, partially verified, inferred, and unavailable endpoints
- [`api-docs/data-models.md`](api-docs/data-models.md) — JSON schemas, date formats, Kendo Grid quirks, and relationships
- [`api-docs/headers.md`](api-docs/headers.md) — Required headers (`X-Requested-With`, `X-CSRF: 1`) & cookies
- [`api-docs/error-handling.md`](api-docs/error-handling.md) — Expired sessions, Kendo errors, defensive decoding rules
- [`api-docs/feature-coverage.md`](api-docs/feature-coverage.md) — Feature availability matrix

---

## Development Setup & Local Build (macOS)

Prerequisites:
- macOS with Xcode 16+ (iOS 17+ SDK)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Python 3.10+ (for the optional standalone API testing environment)

```bash
cd KretaStudent
xcodegen generate
open KretaStudent.xcodeproj
```

Build unsigned from CLI:

```bash
cd KretaStudent
xcodebuild build \
  -project KretaStudent.xcodeproj \
  -scheme KretaStudent \
  -configuration Release \
  -sdk iphoneos \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""
```

---

## Testing

### iOS Unit Tests (`XCTest`)

```bash
cd KretaStudent
xcodebuild test \
  -project KretaStudent.xcodeproj \
  -scheme KretaStudent \
  -destination 'platform=iOS Simulator,name=iPhone 16' \
  CODE_SIGNING_ALLOWED=NO
```

### Standalone Python API Testing Environment

```bash
cd api-tester
python -m unittest discover -s tests -v
python -m kreta_tester.runner --mode mock --report-dir reports
```

---

## GitHub Actions & Downloading Unsigned iOS Builds

Three automated workflows are configured under `.github/workflows/`:

1. **`pr-validation.yml`** — Validates pull requests against `main` (Python API tests + iOS Simulator XCTest + unsigned `iphoneos` build check).
2. **`main-build.yml`** — Runs on every push to `main`, executes all tests, builds an unsigned `KretaStudent.app` and `KretaStudent-unsigned.ipa`, and uploads them as downloadable artifacts.
3. **`manual-build.yml`** — Manually triggerable via **Actions → Manual iOS Unsigned Build → Run workflow** (`Release` or `Debug`).

### How to Download the Unsigned Build

1. Open the repository on GitHub and click the **Actions** tab.
2. Select the latest successful **Main Branch Build (Unsigned iOS)** or **Manual iOS Unsigned Build** workflow run.
3. Scroll to the **Artifacts** section and download `KretaStudent-unsigned-ios-main` (contains `KretaStudent-unsigned.ipa` and `KretaStudent-unsigned.app.zip`).

### Installing on an iPhone (Signing Required)

> **Important:** An unsigned `.app` / `.ipa` **cannot be installed directly on a standard, non-jailbroken iPhone**. iOS requires a valid cryptographic code signature and provisioning profile.

To install on a physical iPhone:
- **Via Xcode (Recommended):** Open `KretaStudent.xcodeproj` on macOS, go to **Signing & Capabilities**, enable **Automatically manage signing**, select your personal Apple ID / Apple Developer team, update the Bundle Identifier if needed, connect your iPhone, and click **Run**.
- **Via Personal Re-signing Tools:** Re-sign `KretaStudent-unsigned.ipa` using your own Apple Developer certificate and provisioning profile (e.g., `codesign` or AltStore / Sideloadly with your personal Apple ID).

---

## Security & Privacy Notes

- **Official IDP Sign-In:** Live sign-in loads the official `https://<institute>.e-kreta.hu/` → `https://idp.e-kreta.hu` OIDC flow inside an isolated `WKWebView` so MFA, anti-forgery tokens, and password autofill work natively without intercepting or storing passwords.
- **Keychain Storage:** Active session cookies are persisted exclusively in the local iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
- **Zero Secrets in Repo or Logs:** Raw captures, tokens, personal data, and signing certificates are excluded via `.gitignore` and never written to logs.

---

## Known Limitations

- **Read-only integration:** Observed KRÉTA web portal captures did not include write APIs for marking homework complete on the server or composing/sending eÜgyintézés messages. Homework completion checkmarks are persisted locally on-device.
- **Full message body unavailable:** The inbox listing endpoint (`POST /api/v1/uzenet/postaladaelemek/beerkezett`) is verified, while fetching full individual message bodies and binary attachments (`files.e-kreta.hu`) was not captured and is not fabricated.
- **Cookie-based session timeout:** KRÉTA web sessions expire after ~45 minutes of inactivity; expired sessions are detected cleanly and prompt re-authentication.
- **No KRÉTA Mobile v3 API:** Only the verified web portal and eÜgyintézés BFF endpoints are integrated.

---

## Extra Features Branch (`extrafeatures`) — Google Classroom & Gemini AI

The optional `extrafeatures` branch adds Google Classroom homework syncing (using persistent **Google OAuth 2.0 iOS PKCE + Refresh Token**) and optional **Gemini AI** deadline analysis without modifying `main`:

1. Create a Google Cloud project (use a personal `@gmail.com` if your school blocks Google Cloud Console) and enable **Google Classroom API**.
2. Under **Google Auth Platform → Audience**, choose **External** and click **Publish App** so refresh tokens do not expire after 7 days.
3. Under **Clients**, create an **iOS** OAuth Client ID (`<prefix>.apps.googleusercontent.com`).
4. Paste the Client ID into **Tasks → Classroom** (or **More → Google Classroom**) in the app and tap **Sign in with Google** with your school Classroom account. No app rebuild or hardcoded URL scheme in `Info.plist` is needed (`ASWebAuthenticationSession` handles the reversed-client-ID callback dynamically at runtime).
5. Optionally paste a **Gemini API Key** from Google AI Studio to generate prioritized task lists and deadline study plans in Hungarian or English.
