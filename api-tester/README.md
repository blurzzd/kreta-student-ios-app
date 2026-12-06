# KRÉTA API Testing Environment (Development Tool)

This standalone Python testing environment validates all verified and partially verified KRÉTA Web Portal & eÜgyintézés BFF endpoints documented in `../api-docs/`.

> **Important:** The production iOS application (`KretaStudent/`) has **zero dependency** on this directory. All fixtures inside `fixtures/` are 100% synthetic and anonymized.

## Capabilities

- Executes all verified endpoint requests against a local mock server serving sanitized dummy fixtures.
- Sanitizes `Cookie` / `Authorization` headers in all traces and reports.
- Validates response envelopes, required/optional field types, and Kendo Grid error payloads.
- Detects missing fields, type mismatches, and schema drift (unexpected new fields).
- Tests auth failure modes (`401` expired session, missing session cookie, missing `X-CSRF: 1` on eÜgyintézés BFF, empty responses, Kendo `Errors`, and maintenance warnings).
- Generates Markdown and JSON validation reports including an explicit list of unverifiable endpoints.

## Usage

Run all automated tests (uses Python standard library `unittest` — no third-party dependencies required):

```bash
cd api-tester
python -m unittest discover -s tests -v
```

Run the validation runner and generate readable Markdown + JSON reports:

```bash
cd api-tester
python -m kreta_tester.runner --mode mock --report-dir reports
```
