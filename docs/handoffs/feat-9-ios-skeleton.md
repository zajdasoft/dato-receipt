# Handoff: iOS app skeleton: the six designed screens in SwiftUI, built and tested on GitHub Actions (#9)

**Branch:** `feat/9-ios-skeleton`
**Issue:** #9 — https://github.com/zajdasoft/dato-receipt/issues/9
**Started:** 2026-11-25
**Status:** completed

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

- [x] `apps/ios/project.yml` + app target + unit-test and UI-test targets — `912da63`
- [x] Sample-data provider protocol and view models (receipt list, reading steps, verification with doubtful fields, save result online/offline, scanner) — `60cd622`
- [x] Six screens and navigation matching the design — `822658f`, `090b028`
- [x] Czech String Catalog — `e1e222c` (display name `InfoPlist.strings` landed in `912da63`)
- [x] Unit tests: Potvrdit disabled until every doubtful field is reviewed; receipt states map to the right labels; offline save shows the keep-the-paper message — `024be70` (written first; green only once CI says so)
- [x] UI test walking the main flow and capturing a screenshot per screen — `024be70` (same)
- [x] `.github/workflows/ios.yml` and `.github/workflows/rust.yml` — `69d35f2`
- [x] `docs/workflow.md` iOS commands; README/AGENTS map if paths change — `b0fab31`
- [x] CI green on the PR: iOS workflow (build, unit + UI tests, `ios-screenshots` artifact) and Rust workflow — ~~**pending**~~ green at `cd98eaa` (2026-11-26, reported by the orchestrator; see Commit log) (added 2026-11-25: no Xcode in the cloud session and `gh` unauthenticated; the orchestrator reads the runs and sends failing logs back)

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

- Q (2026-11-25): Scope alignment (handoff Scope vs issue #9 body) could not be checked — `gh` is not authenticated in the implementing session. Proceeded on the handoff Scope. Please confirm the issue body has not drifted.
- Q (2026-11-25): **Minimum iOS = 17.0** (proposed, per Notes). Reason: `@Observable`/Observation, `NavigationStack` paths and String Catalogs all work from 17; nothing here needs 18 or 26. Apple Foundation Models (iOS 26) will be gated at runtime by the extraction ticket, not by the deployment target. Confirm or change.
- Q (2026-11-25): The String Catalog's source language is English (per the technical frame), so a phone set to English shows the English source values; a Czech phone shows the design's Czech. UI tests force `cs`. Should the app be Czech regardless of the phone's language (drop `en`, make `cs` the development region)?
- Q (2026-11-25): Home-screen name chosen as `Účtenky` (cs) / `Receipts` (en), and bundle id `cz.zajdasoft.DatoReceipt` as a placeholder until the signing ticket. Confirm or name them.
- Q (2026-11-25): Two controls have no behaviour yet because their backends are out of scope: **Celý sken** on Kontrola (no scan image exists) does nothing; **Připojit skener k síti** calls `ReceiptDataProvider.joinNetwork`, which the sample provider ignores (it is enabled only when name and password are filled). Leave as is, hide, or disable?
- Q (2026-11-25): CI pins `macos-15` + `/Applications/Xcode_16.4.app` + an iPhone 16 / iOS 18 simulator, unverified against the current image (cannot read it from here). If the image moved on, the "Select Xcode" / "Pick a simulator" steps print what is installed.

## Commit log

- `024be70` test(ios): acceptance tests for #9 (all failing)
- `912da63` feat(ios): XcodeGen project with app, unit-test and UI-test targets
- `60cd622` feat(ios): receipt model, sample-data provider and view models
- `822658f` feat(ios): six screens and navigation matching the design
- `e1e222c` feat(ios): Czech String Catalog
- `69d35f2` ci: iOS simulator build and tests, Rust fmt/clippy/tests
- `b0fab31` docs: iOS commands, conventions and map entries
- `090b028` refactor(ios): unambiguous tone colour helpers and font expressions
- 2026-11-25: pushed; **CI results pending** — the orchestrator reads the `iOS` and `Rust` runs on PR #10. Rust commands (`cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace`) are green locally.
- 2026-11-26: **CI green at `cd98eaa`** (reported by the orchestrator, which read the runs): iOS workflow run 45691782488, job "Simulator build and tests", every step succeeded (build + tests 3m52s, so all unit and UI tests passed on the first run); Rust workflow run 45691782563 succeeded. The `ios-screenshots` artifact (id 15059940123) holds all 8 PNGs: `01-ucty`, `02-skenovani`, `03-cteni`, `04-kontrola`, `04-kontrola-zkontrolovano`, `05-ulozeno`, `05-ulozeno-offline`, `06-skener`. The orchestrator viewed them and says they match the design.

## Notes back to analysis

- **No TDD loop per task.** Without a Swift toolchain the RED→GREEN cycle could not run locally: the acceptance tests were committed first (`024be70`), the app after, and the first real run of all of them is CI. Every catalog key used in Swift was cross-checked against `Localizable.xcstrings` by a script (none missing, none unused).
- **Checkpoint after the tests** was not held as a pause: the orchestrator directed a straight run to push and report.
- **R8, partly.** `VerificationViewModel.confirm()` sends `ReceiptConfirmationRequest` with the reviewed fields and `confirmedAt`; *who* confirmed and *which fields were edited* need user identity and field editing, which come with storage/extraction tickets.
- **R1.** "Papír můžeš vyhodit" appears only on the online Uloženo variant (`SaveOutcome.storedAndUploaded`); the list's waiting state says "papír si nech". Unit- and UI-tested.
- **Design deviations:** system font on Dynamic Type text styles (sizes approximate the canvas: 30 → largeTitle, 28/26 → title, 24 → title2, 19 → title3, 16 → callout, 15 → subheadline, 13 → footnote, 12 → caption); system navigation bar hidden in favour of the design's own back links, which also removes the swipe-back gesture; light appearance forced (`UIUserInterfaceStyle` + `.preferredColorScheme(.light)`) until dark mode is designed; SF Symbols for icons; the scanner and receipt drawings are simple SwiftUI shapes.
- **Amounts and dates** are always formatted Czech-style (`cs_CZ`, Europe/Prague) whatever the phone's region — the receipts are Czech documents.
- **Visual nit (2026-11-26, from the orchestrator's screenshot check):** on `01-ucty` the scanner chip "DS-80W připraven" wraps onto two lines. Left as is (no source changes in the completion step); the likely fix is `.fixedSize()`/`.lineLimit(1)` on the chip text, or letting the header's `ViewThatFits` fall back to the stacked layout sooner. Small follow-up or a UAT item.
- **Open questions above stay open for the operator** (scope check against the issue, iOS 17 floor, Czech-only vs English source, display name / bundle id, the two controls with no behaviour yet, Xcode pin — the pin worked on this run).

## Review

(reviewer appends a dated entry per run)

## UAT

(after review)
