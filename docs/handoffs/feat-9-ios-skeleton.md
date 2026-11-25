# Handoff: iOS app skeleton: the six designed screens in SwiftUI, built and tested on GitHub Actions (#9)

**Branch:** `feat/9-ios-skeleton`
**Issue:** #9 — https://github.com/zajdasoft/dato-receipt/issues/9
**Started:** 2026-11-25
**Status:** in-progress

## Scope (from issue body)

The first runnable iOS app (`apps/ios`), Phase 3 of `docs/design.md`, UI only: the six screens of the approved design canvas with sample data and real navigation, so the flow can be clicked through in the simulator. No scanner, extraction, storage or Rust bridge yet.

Screens (design: `docs/ui/mobile/*.dc.html`, copies of https://claude.ai/artifact/4Yzem31yRa1RDCD6JGscvD):
1. **Účtenky** — scanner status chip (→ Skener), "Skenovat skenerem", "Vyfotit telefonem", sections "Ke kontrole" and "Hotové" with per-receipt state.
2. **Skenování** — "Vlož účtenku do skeneru", waiting state, cancel.
3. **Čtení účtenky** — step list, "Ke kontrole", "Naskenovat další".
4. **Kontrola** — merchant with `IČO` verified, date, payment, items, VAT, total; doubtful field highlighted; **Potvrdit disabled until every doubtful field is reviewed**.
5. **Uloženo** — online and offline variants.
6. **Skener** — scanner card, network form.

Technical frame: SwiftUI; XcodeGen (`apps/ios/project.yml`, no committed `.xcodeproj`); English source, Czech user-facing text via String Catalog; view models over a sample-data provider behind a protocol; accessibility (Dynamic Type, VoiceOver labels, 44 pt targets); CI `ios.yml` (macOS runner, path-filtered to `apps/ios/**` and itself, simulator build + tests, no signing, UI-test screenshots as artifact) and `rust.yml` (Linux: fmt, clippy, tests); iOS commands in `docs/workflow.md`.

Out of scope: Rust/UniFFI bridge, scanner, camera, extraction, ISDOC, storage, OneDrive, signing, TestFlight, Android.

### Acceptance

1. The iOS workflow is green on the PR: the app builds for the simulator and all unit and UI tests pass.
2. The workflow's artifact holds screenshots of all six screens, matching the design in layout and Czech copy.
3. On Kontrola, Potvrdit is disabled until the doubtful field is reviewed (unit test and UI test).
4. The Rust workflow is green on the PR.
5. No user-facing string is hard-coded in a view.

## Notes from analysis

- **No Swift toolchain for iOS in the cloud session.** Linux cannot build SwiftUI. The only build and test signal is the GitHub Actions macOS workflow on the PR: push, read the run, fix, repeat. Keep pushes purposeful — macOS minutes are scarce (GitHub Free counts them 10×); do not add matrix builds or extra simulators. Read run results with `gh run list` / `gh run view --log-failed` if `gh` works in the session, otherwise note in the ledger that the operator/orchestrator must read them.
- **Runner:** pin a concrete `macos-*` image and select a concrete Xcode with `xcode-select` (check what the image ships); install XcodeGen with Homebrew (or a pinned release binary). Use `xcodebuild -destination 'platform=iOS Simulator,name=<an iPhone the image has>'`, `CODE_SIGNING_ALLOWED=NO`. Save screenshots from the UI test as `XCTAttachment`s with `lifetime = .keepAlways` and extract them from the `.xcresult` (e.g. `xcrun xcresulttool export attachments`), or write them to a directory the workflow uploads with `actions/upload-artifact`.
- **Minimum iOS:** propose one and record the reason here. On-device extraction later (Apple Foundation Models) needs iOS 26 on supported devices, but this ticket must not depend on it; iOS 17 is a reasonable floor for now unless the runner's Xcode makes something else simpler.
- **Design fidelity:** the `.dc.html` files are HTML; read them for layout, spacing, colours (palette in `docs/ui/mobile/README.md`), copy and behaviour. Use the system font instead of Inter. Build colours as asset-catalog colours or a small `Theme`; no dark mode required yet but do not hard-code white text on assumptions that break it badly.
- **Copy:** take Czech strings verbatim from the design. The placeholders `[OBCHOD]`, `[DATUM]`, `[ČÁSTKA]`, `[NÁZEV SÍTĚ]` become sample data in the provider, not strings in the catalog. Sample data may reuse the Hornbach receipt shown in the design; never add card numbers.
- **Rules:** source code, identifiers and comments in English (operator rule); R6 (kind Czech, never "chyba" without what to do), R1 (the "Papír můžeš vyhodit" message only in the online-confirmed state), R7 (PR shows screenshots), R8 (doubtful field cannot be confirmed past unseen). No abbreviations in identifiers (`docs/workflow.md`).
- **Workflow files:** if pushing `.github/workflows/*` is refused for lack of the `workflow` permission, write a Blocker with the exact error; do not work around it.
- Parameters: `docs/workflow.md`. Review rules: `docs/review-rules.md`.

## Tasks

- [ ] `apps/ios/project.yml` + app target + unit-test and UI-test targets
- [ ] Sample-data provider protocol and view models (receipt list, reading steps, verification with doubtful fields, save result online/offline, scanner)
- [ ] Six screens and navigation matching the design
- [ ] Czech String Catalog
- [ ] Unit tests: Potvrdit disabled until every doubtful field is reviewed; receipt states map to the right labels; offline save shows the keep-the-paper message
- [ ] UI test walking the main flow and capturing a screenshot per screen
- [ ] `.github/workflows/ios.yml` and `.github/workflows/rust.yml`
- [ ] `docs/workflow.md` iOS commands; README/AGENTS map if paths change

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

## Commit log

- (none yet)

## Notes back to analysis

(none yet)

## Review

(reviewer appends a dated entry per run)

## UAT

(after review)
