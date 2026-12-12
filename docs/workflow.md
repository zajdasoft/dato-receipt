# Workflow parameters — dato-receipt

The parameters of the workflow this repository declares. `AGENTS.md` carries the
declaration and points here; every canonical agent and command begins with Step 0:
read this file and honor it throughout. Project-owned — no tool writes it. It may
only add constraints to `FLE-J3` (`FLE-2J//vp/wk:gv`). The main branches are in the
declaration (`FLE-J3//t3/75`).

- **TASK_RUNNER:** `cargo` (Rust workspace); `xcodegen` + `xcodebuild` inside `apps/ios` (macOS only); `gradle` inside `apps/android` once it exists
- **TEST_COMMANDS:**
  - full suite: `cargo test --workspace`
  - single package/module: `cargo test -p <crate>`
  - affected-only: `n/a`
  - iOS app (macOS, from `apps/ios`): `xcodegen generate && xcodebuild test -project DatoReceipt.xcodeproj -scheme DatoReceipt -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO -skip-testing:DatoReceiptUITests/ScreenWalkUITests/testEveryScreenInDarkAppearance`; the dark walk runs alone with the simulator in dark appearance (`xcrun simctl ui booted appearance dark`, then the same command with `-only-testing:` instead of `-skip-testing:`). Xcode 26: App Store Connect accepts only builds made with the iOS 26 SDK or later; both workflows pin Xcode 26.3
  - CI: `.github/workflows/rust.yml` (Linux) and `.github/workflows/ios.yml` (macOS runner; the only iOS signal from a Linux session — UI-test screenshots land in the `ios-screenshots` artifact)
  - TestFlight: `.github/workflows/testflight.yml` signs the iOS app and uploads it to TestFlight (internal testers only). Manual dispatch (once the workflow is on `main`), or any push to a `testflight/**` branch, including creating one at an existing commit (no paths filter: these branches exist only to ship builds); never on pull requests. Needs `DEVELOPMENT_TEAM` in `apps/ios/project.yml` and the secrets `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_KEY` (the `.p8` content or its base64; key role Admin); while the Team ID is `TEAMID_PENDING` the run uploads nothing. The build number is the run number. Signing is automatic and cloud-managed: no certificate, profile or key is committed.
- **BUILD_COMMANDS:** `cargo build --workspace`; the scanner tool alone: `cargo build --release -p scan-cli`; iOS (from `apps/ios`): `xcodegen generate && xcodebuild build -project DatoReceipt.xcodeproj -scheme DatoReceipt -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO`
- **LINT_COMMANDS:** `cargo fmt --all --check`; `cargo clippy --workspace --all-targets -- -D warnings`
- **FOUNDATIONAL_PATHS:** a change here means run everything and treat UAT as live:
  - `crates/receipt-core/**` — every app depends on it
  - `Cargo.toml`, `Cargo.lock`, `rustfmt.toml`
- **PROJECT_RULES_FILES:**
  - `docs/review-rules.md`
- **HANDOFF_DIR:** `docs/handoffs`
- **INTEGRATION_TEST_DIR:** `<crate>/tests/` per crate
- **UNIT_TEST_CONVENTIONS:** a `#[cfg(test)] mod tests` at the bottom of the file under test; integration tests in the crate's `tests/` directory. Hardware and external services are replaced by fakes of their traits, never by a real scanner or network in the test suite. iOS: XCTest unit tests in `apps/ios/DatoReceiptTests` (view models and services against fakes of the service protocols in `DatoReceiptTests/Fakes`), UI tests in `apps/ios/DatoReceiptUITests` against the sample services; folder map in `apps/ios/README.md`.
- **PROJECT_NOTES:**
  - Read `docs/design.md` before writing code; the receipt lifecycle and the user-confirmation rule live there.
  - Rust edition 2024, 2-space indentation (`rustfmt.toml`).
  - iOS: Swift 6 language mode, SwiftUI, iOS 17 minimum, 2-space indentation; the Xcode project is generated from `apps/ios/project.yml` and never committed. Source in English; user-facing text only through `Localizable.xcstrings` (dot-notation keys, complete `en` and `cs`; the phone's language picks, English is the fallback).
  - Identifiers may use commonly known abbreviations — ones a reader meets outside this codebase, such as `id`, `url`, `info`, `vat`, `ocr`, `pdf`, `api`, `usb`, `crn`, `wifi`. Shortenings made up for the code stay forbidden: `document`, not `doc`; `configuration`, not `config`; `repository`, not `repo`; `service`, not `svc`; `error`, not `err`.
  - Typed errors (`thiserror` in libraries); no `unwrap`/`expect` outside tests.
  - Minimal comments; doc comments on public items only; no section divider comments.
  - Commit messages: Conventional Commits, `type(scope): subject` (`FLE-2J//6p/uc` asks for a one-line summary).
  - User-facing text is Czech on a Czech phone and English on any other (operator, #9). The people using the apps are not technical: messages are kind, specific, and never say "error".
  - Things that only show on the hardware (scanner, speaker, power cut) are verified in UAT in the car, not claimed from tests.
