# Dato Receipt

Receipts are scanned the moment they land in your hand, read by an LLM,
confirmed by the user and turned into ISDOC. The apps are the first piece of
mobile Dato. Monorepo for every related app.
This file is a map and states no rule of its own (`FLE-QS//rf/y7`).

## Workflow

This repository is worked under `FLE-J3`.

- **Trunk:** `main`
- **Environment branches:** `n/a`
- **Direct paths:** `n/a`
- **Parameters:** `docs/workflow.md`

## Where things are

- `crates/receipt-core` — shared, platform-independent receipt domain.
- `crates/scanner-escl2` — the Epson ESC/I-2 scanner protocol (messages, session, page image).
- `crates/scanner-ffi` — UniFFI bridge over `scanner-escl2` for the mobile apps.
- `apps/ios` — the iOS app (SwiftUI, XcodeGen `project.yml`; not in the Cargo workspace).
- `apps/android` — the Android app (Kotlin, Jetpack Compose, Gradle; not in the Cargo workspace).
- `apps/desktop` — planned: macOS and Windows tray apps for connecting and setting up the scanner.
- `apps/scan-cli` — command-line tool that drives the scanner over its Wi-Fi.
- `.github/workflows/` — CI: `rust.yml` (fmt, clippy, tests) and `ios.yml` (simulator build, tests, screenshots).
- `docs/ui/mobile/` — the approved mobile UI design, one `.dc.html` per screen.
- `docs/design.md` — product and architecture design; read it before writing code.
- `docs/workflow.md` — workflow parameters: commands, test conventions, project notes.
- `docs/review-rules.md` — this project's review rules, walked after the canon's core rules.
- `docs/handoffs/` — handover protocols, one per ticket branch.
- `docs/carplay-entitlement-request.md` — draft of the CarPlay entitlement request to Apple.
- `LICENSE` / `NOTICE` — Apache License 2.0 text and the copyright and names notice.
