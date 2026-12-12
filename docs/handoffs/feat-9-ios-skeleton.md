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

- [x] `apps/ios/project.yml` + app target + unit-test and UI-test targets — `912da63`
- [x] Sample-data provider protocol and view models (receipt list, reading steps, verification with doubtful fields, save result online/offline, scanner) — `60cd622`
- [x] Six screens and navigation matching the design — `822658f`, `090b028`
- [x] Czech String Catalog — `e1e222c` (display name `InfoPlist.strings` landed in `912da63`)
- [x] Unit tests: Potvrdit disabled until every doubtful field is reviewed; receipt states map to the right labels; offline save shows the keep-the-paper message — `024be70` (written first; green only once CI says so)
- [x] UI test walking the main flow and capturing a screenshot per screen — `024be70` (same)
- [x] `.github/workflows/ios.yml` and `.github/workflows/rust.yml` — `69d35f2`
- [x] `docs/workflow.md` iOS commands; README/AGENTS map if paths change — `b0fab31`
- [x] CI green on the PR: iOS workflow (build, unit + UI tests, `ios-screenshots` artifact) and Rust workflow — ~~**pending**~~ green at `cd98eaa` (2026-11-26, reported by the orchestrator; see Commit log) (added 2026-11-25: no Xcode in the cloud session and `gh` unauthenticated; the orchestrator reads the runs and sends failing logs back)

### Rework after review (operator, 2026-12-02)

- [x] Language follows the phone: complete `en` values for every key in the String Catalog alongside `cs`; English is the fallback for every other language. Tests over both localizations (acceptance 7) — `34bc060` (no app change was needed: every key already had `en` and `cs`, and `en` is the development region; the tests now pin it), `0f87c77` (docs); ~~CI pending~~ green at `015b32c` (2026-12-03)
- [x] CI gate: a cheap Ubuntu job decides whether the macOS job runs — skip it when the push (`before..after` on `synchronize`, the full PR diff otherwise) touches nothing under `apps/ios/**` or `.github/workflows/ios.yml`; show it on this PR with a handoff-only push (acceptance 8) — `e3597fa`; ~~CI pending~~ green at `015b32c` (gate `ios=true`, macOS ran); the handoff-only demonstration push is the commit carrying this line (2026-12-03), orchestrator to confirm the macOS job shows "skipped" with the workflow green
- [x] R8: the confirmation record carries who confirmed (the device's user until accounts exist) and which fields were edited; unit test (acceptance 9) — `34bc060`, `34c6576`; ~~CI pending~~ green at `015b32c` (2026-12-03)
- [x] Cosmetic: scanner chip "DS-80W připraven" and badge "Čeká na signál · papír si nech" on one line; the Uloženo card shows the short merchant name ("Hornbach Baumarkt CS") as in the design (acceptance 10) — `34c6576`; ~~CI pending~~ green at `015b32c`, screenshots checked by the orchestrator (2026-12-03)
- [x] `docs/workflow.md`: identifiers may use commonly known abbreviations (`info`, `url`, `id`, …); project-made shortenings (`repo`, `svc`, `doc`, `config`, …) stay forbidden. `ScannerInfo` stays. — `0f87c77`

### Rework from UAT on TestFlight (operator, 2026-12-04)

- [x] Dark mode: follow the system appearance; dark variants for every palette colour (asset-catalog colours or a Theme with dynamic colours), contrast 4.5:1, status colours told apart by lightness; illustrations legible on dark. Remove any forced light mode (acceptance 11) — `9ffe0c5` (tests), `35719be`, `67878d9`; ~~CI pending~~ green at `f1124a7`, dark screenshots checked by the orchestrator (2026-12-04)
- [x] UI test screenshots of all six screens in dark mode as well as light, in the CI artifact — `9ffe0c5`, `67878d9`; ~~CI pending~~ green at `f1124a7`, artifact 15899296653 (2026-12-04)

### Rework: simplified app and code structure (operator, 2026-12-05)

- [x] Restructure the code: design system (tokens + reusable components with previews) / screens as MVVM (view + view model per screen, one navigation coordinator) / services behind protocols with sample implementations; folder map in `apps/ios/README.md` (acceptance 17) — `579a39c` (tests), `d788b2f`, `ed79b0b`, `7b8bdff`; ~~CI pending~~ green at `a8f8fb0`
- [x] Remove the reading/verification screens and their models (Čtení, Kontrola with fields/IČO/VAT) and the tests that only covered them — `579a39c`, `ed79b0b`
- [x] New screens per `docs/ui/mobile/`: Účtenky (history + Skenovat with scanner state + Vyfotit + gear), Skenování, Je čitelná?, Popiš svůj nákup, Uloženo, Detail with ⋯ menu, Nastavení (acceptance 12) — `ed79b0b`; ~~screenshots pending CI~~ screenshots in artifact 15931449731
- [x] Describe: Uložit disabled for empty/whitespace text (acceptance 13) — `579a39c` (`DescribeViewModelTests`, `FlowUITests`), `ed79b0b`; ~~CI pending~~ green at `a8f8fb0`
- [x] File-name builder service with tests (acceptance 14) — `579a39c` (`ReceiptFileNameBuilderTests`), `ed79b0b`; ~~CI pending~~ green at `a8f8fb0`
- [x] Delete flow with confirmation, local + remote via protocols (acceptance 15); R1 message rule (acceptance 16) — `579a39c` (`DetailViewModelTests`, `ReceiptLibraryTests`, `DoneViewModelTests`, `FlowUITests`), `ed79b0b`; ~~CI pending~~ green at `a8f8fb0`
- [x] UI tests and light/dark screenshots of all seven screens; keep localization (cs/en) and the dark-pass pixel check (fail on unmeasurable brightness — review round 3 should-fix 1) — `579a39c`, `7b8bdff`; ~~**CI pending**~~ green at `a8f8fb0`, iOS run 47517049458, artifact 15931449731 (2026-12-05)

### Ship the simplified flow to TestFlight (operator-approved, 2026-12-05, via the orchestrator)

- [x] Marketing version 0.1.0 → 0.2.0 in `apps/ios/project.yml` (app and DesignSystem framework; build number stays the run number); the screen walk checks "Dato Účtenky 0.2.0" on Nastavení — `3e320ad`; CI pending
- [x] `testflight.yml`: a new `testflight/**` branch at an existing commit must upload — `3e320ad`; CI pending (the TestFlight run itself starts when the orchestrator fast-forwards `testflight/simplified-flow`)

### Working demo for the operator (2026-12-06)

- [x] Decisions: fallback name `uctenka`, 80-char cap, phone time zone, hide buttons without behaviour — `262172c` (tests), `d320c2a`; ~~CI pending~~ green at `ed34622`
- [x] Fix: on replace, store the new file first, delete the old only after it is confirmed stored (acceptance 19) — `262172c` (`ReceiptLibraryTests`, incl. offline and failed upload), `d320c2a`; ~~CI pending~~ green at `ed34622`
- [x] Real camera: VisionKit document scanner, multi-page, permission strings cs/en — `d320c2a`; device-only, operator checks on the phone
- [x] Real PDF composer and persistent local store (PDFs + index survive restart) — `262172c` (`ImagePDFComposerTests`, `FileReceiptStoreTests`), `d320c2a`; ~~CI pending~~ green at `ed34622`
- [x] OneDrive via iOS Files: folder picked once (security-scoped bookmark), write/rename/delete `Účtenky/<year>/<month>/…pdf`, upload state from the provider (R1) — `262172c` (`FolderRemoteStoreTests` against a plain folder), `d320c2a`; the OneDrive part is device-only
- [x] Scanner button: "Připravujeme" disabled state; Nastavení shows the picked folder and lets the user change it — `c5361e3`, `d320c2a`; ~~CI pending~~ green at `ed34622`
- [ ] New TestFlight build via `testflight/simplified-flow`

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

- Q (2026-11-25): ~~Scope alignment (handoff Scope vs issue #9 body) could not be checked — `gh` is not authenticated in the implementing session. Proceeded on the handoff Scope. Please confirm the issue body has not drifted.~~ — answered 2026-12-02: `gh api` now works here; the issue's "Change approved by the operator" section matches the rework Tasks and acceptance 7–10.
- Q (2026-11-25): **Minimum iOS = 17.0** (proposed, per Notes). Reason: `@Observable`/Observation, `NavigationStack` paths and String Catalogs all work from 17; nothing here needs 18 or 26. Apple Foundation Models (iOS 26) will be gated at runtime by the extraction ticket, not by the deployment target. Confirm or change.
- Q (2026-11-25): The String Catalog's source language is English (per the technical frame), so a phone set to English shows the English source values; a Czech phone shows the design's Czech. UI tests force `cs`. Should the app be Czech regardless of the phone's language (drop `en`, make `cs` the development region)?
- Q (2026-11-25): Home-screen name chosen as `Účtenky` (cs) / `Receipts` (en), and bundle id `cz.zajdasoft.DatoReceipt` as a placeholder until the signing ticket. Confirm or name them.
- Q (2026-11-25): Two controls have no behaviour yet because their backends are out of scope: **Celý sken** on Kontrola (no scan image exists) does nothing; **Připojit skener k síti** calls `ReceiptDataProvider.joinNetwork`, which the sample provider ignores (it is enabled only when name and password are filled). Leave as is, hide, or disable?
- Q (2026-11-25): CI pins `macos-15` + `/Applications/Xcode_16.4.app` + an iPhone 16 / iOS 18 simulator, unverified against the current image (cannot read it from here). If the image moved on, the "Select Xcode" / "Pick a simulator" steps print what is installed.

- Q (2026-12-05): **File-name fallback.** When nothing of the description survives sanitising (e.g. "!!!"), the name becomes `YYYY-MM-DD_HH-MM_receipt.pdf`. English like the code; `uctenka` would match the Czech folder. Keep `receipt`?
- Q (2026-12-05): **Length cap = 80 characters** for the description part (whole name ≤ 17 + 80 + `_N` + `.pdf`, far under OneDrive's 255 and its 400-character path). Cut at a word boundary; a single longer word is cut hard. Confirm or name another cap.
- Q (2026-12-05): **Time zone** of the file name and of the history dates is the phone's own (the user's local time); the earlier screens forced Europe/Prague. Prague always, or the phone's zone?
- Q (2026-12-05): **Controls without behaviour yet**, as before: "Připojit jiný skener" (Wi-Fi setup, #7), "Odhlásit" and the "Složka" row (OneDrive ticket) do nothing on tap. Leave, hide or disable?
- Q (2026-12-05): **Opravit popis** reuses the Popiš screen with the saved text, back link "Zpět", and returns to the Detail after Uložit (no Uloženo screen). The PDF is uploaded again under the new name and the old remote file deleted. **Naskenovat znovu** from Detail goes Skenování → Je čitelná? → Popiš (pre-filled) → Uloženo, keeping the receipt and its date. Is that the intended flow?
- Q (2026-12-05): **⋯ menu** is the system iOS menu (it looks like every iOS menu, not exactly like the canvas popover; Odstranit in system red). The confirmation is a system alert "Odstranit účtenku? / Smaže se z telefonu i z OneDrive." with Odstranit / Nechat. OK?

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
- 2026-12-02 rework:
  - `34bc060` test(ios): language, confirmation-record and short-name tests for #9 rework (failing)
  - `34c6576` feat(ios): confirmer and edited fields in the confirmation record; one-line chip and badge; short merchant name
  - `e3597fa` ci(ios): skip the macOS job when a push leaves apps/ios untouched
  - `0f87c77` docs(workflow): allow commonly known abbreviations; language follows the phone
  - pushed together with this ledger entry; **CI results pending** (the orchestrator reads them). Expected: iOS run with the gate job reporting `ios=true` and the macOS job running all unit tests (new: `LocalizationTests`, two R8 tests) and 5 UI tests (new: English, German fallback), artifact with 9 PNGs (new `07-receipts-en`); Rust workflow not triggered (no Rust or `rust.yml` change), ~~its last green run stays at `cd98eaa`~~ — correction 2026-12-03: it did run, because the `pull_request` paths filter sees the whole PR diff, which adds `rust.yml`.
- 2026-12-03: **CI green at `015b32c`** (reported by the orchestrator, which read the runs): iOS run 46970865100, "Decide whether iOS changed" success and "Simulator build and tests" success (all unit and UI tests, including `LocalizationTests`, the R8 tests and the English/German UI tests); Rust run 46970865027 "fmt, clippy, tests" success. Artifact `ios-screenshots` (id 15653714932) holds 9 PNGs including `07-receipts-en`. Orchestrator's check: on `01-ucty` the chip "DS-80W připraven" and "Čeká na signál · papír si nech" are each on one line; `05-ulozeno` and `05-ulozeno-offline` show "Hornbach Baumarkt CS"; the English screen is correct.
- 2026-12-03: this ledger-only commit is the **acceptance-8 demonstration push**: the gate should report `ios=false` and the macOS job "skipped", with the workflow green. Orchestrator to confirm.
- 2026-12-04 dark-mode rework:
  - `9ffe0c5` test(ios): dark-mode tests for #9 (failing)
  - `35719be` feat(ios): dark mode — the app follows the system appearance
  - pushed together with this ledger entry; **CI results pending**. Expected: the gate reports `ios=true` and the macOS job passes the new `ThemeTests`, `ThemeUsageTests` and the dark UI walk. `ios-screenshots` then holds 16 PNGs: the earlier 9 plus `01-ucty-dark`, `02-skenovani-dark`, `03-cteni-dark`, `04-kontrola-dark`, `04-kontrola-zkontrolovano-dark`, `05-ulozeno-dark`, `06-skener-dark`.
- 2026-12-04: run on `8ed6ab3` (iOS 47441933956, Rust 47441933993) green, but **acceptance 11 not met**: all seven `*-dark` screenshots were light, status bar included. Cause, with evidence: the device never switched. The status bar (drawn by the system, not the app) is dark-on-light; the app forces nothing (no `UIUserInterfaceStyle`, `preferredColorScheme` or `overrideUserInterfaceStyle`); and `ThemeTests.testPaletteColoursResolveByAppearance` passed, so every colour resolves to its dark hex. So `XCUIDevice.shared.appearance = .dark` in the UI test never reached the simulator on this runner.
  - `67878d9` fix(ios): run the dark walk with the simulator in dark appearance; fail on a light dark screenshot. `ios.yml` now does `build-for-testing`, then a light pass (`simctl ui … appearance light`, everything except the dark walk), then `simctl ui … appearance dark` and the dark walk alone. The UI test samples a background pixel of every walk screenshot: brightness must be < 0.25 for `-dark`, > 0.75 for light.
  - pushed with this entry; ~~**CI pending**~~ green, see the next entry. Expected: steps "Test in light appearance" and "Test the six screens in dark appearance" both green; the dark step's log prints `dark` from `simctl ui … appearance`; 16 PNGs, with the seven `-dark` ones dark, status bar included.
- 2026-12-04: **CI green at `f1124a7`**: iOS run 47443150772, with steps "Decide whether iOS changed", "Simulator build and tests" (light pass and dark pass; the dark step's log prints `dark` from `simctl ui … appearance`), and Rust run 47443150783 "fmt, clippy, tests". Artifact `ios-screenshots` (id 15899296653) holds 16 PNGs: the 9 light ones plus `01-ucty-dark`, `02-skenovani-dark`, `03-cteni-dark`, `04-kontrola-dark`, `04-kontrola-zkontrolovano-dark`, `05-ulozeno-dark`, `06-skener-dark`. Every dark background pixel is (17, 20, 19) = `#111413`. The orchestrator viewed the dark contact sheet: all seven dark screens are dark and legible, the status colours are distinct, the illustrations are readable and the disabled Potvrdit is clear. Acceptance 11 met.
- 2026-12-04: this ledger-only commit marks the dark-mode rework completed; the CI gate should skip the macOS job on it.

- 2026-12-05 rework (simplified app and code structure):
  - `579a39c` test(ios): tests for the simplified flow and code structure, #9 rework (failing)
  - `d788b2f` feat(ios): DesignSystem framework with tokens, components and previews
  - `ed79b0b` feat(ios): seven screens as MVVM over injected services; old reading and verification removed
  - `7b8bdff` docs(ios): folder map in apps/ios/README.md; CI runs the renamed dark walk
  - Locally (Linux, Swift 6.2.1 toolchain in a scratch SwiftPM harness, Swift 6 language mode): `Model/`, `Services/`, `Navigation/` state and all view models compile without warnings, and the 65 unit tests over them pass (file names, library, view models, coordinator, date formatting, R1 texts against the catalog JSON). SwiftUI, the DesignSystem, theme, architecture and UI tests need the macOS CI.
  - pushed with this entry; ~~**CI pending**~~ green, see the next entry. Expected: gate `ios=true`; light pass runs all unit tests and the UI tests except the dark walk; dark pass runs `ScreenWalkUITests/testEveryScreenInDarkAppearance`. `ios-screenshots` then holds `01-ucty`, `02-skenovani`, `03-citelna`, `04-popis`, `05-ulozeno`, `06-detail`, `07-nastaveni` and `06-detail-menu`, each also `-dark`, plus `05-ulozeno-offline`, `06-detail-odstranit`, `08-receipts-en`.

- 2026-12-05: **CI green at `a8f8fb0`** on the first push of the rework: iOS run 47517049458 — "Decide whether iOS changed" success, "Simulator build and tests" success (build for testing, "Test in light appearance" with every unit test and the light UI tests, "Test the seven screens in dark appearance" with `ScreenWalkUITests/testEveryScreenInDarkAppearance`; 12 m 56 s job time). Rust run 47517049454 success. Artifact `ios-screenshots` (id 15931449731) holds 19 PNGs: `01-ucty`, `02-skenovani`, `03-citelna`, `04-popis`, `05-ulozeno`, `06-detail`, `06-detail-menu`, `07-nastaveni`, the same eight `-dark`, plus `05-ulozeno-offline`, `06-detail-odstranit`, `08-receipts-en`. I sampled the background pixel of each: every `-dark` one `(17, 20, 19)` = `#111413`, every light one `(245, 246, 243)` = `#F5F6F3` (the alert one is dimmed by the system, as expected, and is not checked). I viewed all of them: layout and Czech copy follow `docs/ui/mobile/`; R1 reads "Uloženo. Papír můžeš vyhodit." online and "Uloženo v telefonu. / Nahraju, až bude signál. Papír si zatím nech." offline; Uložit is grey with "Bez popisu nejde uložit"; the delete alert asks first; the English list is complete. **Status stays `in-progress`** until the orchestrator has checked the screenshots.

- 2026-12-05 TestFlight request (orchestrator): `testflight/simplified-flow` was pushed at `8521124` and no TestFlight run started, because the push trigger's `paths` filter sees no changed files on a new branch at an existing commit.
  - `3e320ad` ci(ios): version 0.2.0; every push to a testflight/** branch uploads. Pushed with this entry; **iOS CI pending** (gate `ios=true` because `apps/ios/project.yml` and two test files changed).

- 2026-12-06 working demo (operator-approved, via the orchestrator):
  - `262172c` test(ios): tests for the working demo, #9 (failing)
  - `c5361e3` feat(ios): PDF preview, captured pages and a disabled scan button in the design system
  - `d320c2a` feat(ios): working demo — camera, PDF, persistent history, OneDrive via Files
  - `7dd2de1` docs(ios): folder map with Platform, Storage and live services
  - Locally (Linux harness, Swift 6 mode): the non-UI layer compiles without warnings and its 86 unit tests pass, among them the acceptance-19 tests and `FileReceiptStoreTests`. `Platform/`, the views and the platform tests need the macOS CI.
  - pushed with this entry; ~~**CI pending**~~ green, see the next entry.

- 2026-12-06: **CI green at `ed34622`**: iOS run 47624576711. It covers the build, the light pass with every unit test (among them `FolderRemoteStoreTests` and `ImagePDFComposerTests` on the simulator) and the light UI tests, and the dark pass with the seven-screen walk. Rust run 47624576787 succeeded. Artifact `ios-screenshots` (id 15977446784) holds 20 PNGs, all on the sample services: dark backgrounds `#111413`, light `#F5F6F3`. I viewed them: the layout is unchanged; Nastavení shows only the scanner row and "Složka · OneDrive › Účtenky › rok › měsíc · Změnit", without "Připojit jiný skener" or the account row; and "Dato Účtenky 0.2.0". The live-only states ("Připravujeme", the folder hint, camera shots, the PDF preview) do not appear in CI screenshots; they are checked on the phone.
  - **Operator checks on the phone (acceptance 18), TestFlight build from this branch:**
    1. Have the OneDrive app installed, signed in, and enabled in Files (Files → … → Edit → OneDrive on).
    2. Účtenky: Skenovat is grey with "Připravujeme"; the history is empty on the first launch.
    3. Vyfotit → camera permission in the phone's language → the document scanner finds the receipt's edges. Take two shots of a long receipt, then Uložit in the scanner.
    4. Je čitelná? shows both shots and zooms with a pinch. "Vyfotit znovu" retakes; "Ano, pokračovat" goes on.
    5. Popiš: type a description with diacritics; Uložit stays grey for empty or space-only text. The first Uložit shows the hint and opens the folder picker: choose a OneDrive folder.
    6. Uloženo: note which message appears and whether it changes within a minute. "Uloženo. Papír můžeš vyhodit." means OneDrive reported the upload. "Uloženo v telefonu… Papír si zatím nech." means it is still uploading. "Uloženo do složky… Papír si zatím nech." means the provider does not report it (then R1 needs the OneDrive API). The card shows the description.
    7. In the OneDrive app (or on the web), `<chosen folder>/Účtenky/2026/12/2026-12-06_HH-MM_<description without diacritics>.pdf` exists and opens with both pages.
    8. Swipe the app away and reopen it: the receipt is still in the history with its state. Detail shows the PDF and zooms.
    9. Detail ⋯ → Opravit popis → change the text → Uložit: in OneDrive the new name appears and the old file goes away (shortly after, or once the upload is confirmed).
    10. Detail ⋯ → Vyfotit znovu → new shots → Ano → Popiš (pre-filled) → Uložit: the file is replaced.
    11. Detail ⋯ → Odstranit → the alert asks; "Nechat" keeps the receipt; "Odstranit" removes it from the history and the file from OneDrive.
    12. Nastavení: "Epson DS-80W · Připravujeme", Složka shows the chosen folder; Změnit opens the picker again. Version 0.2.0.
    13. Airplane mode: save one → "Uloženo v telefonu"/"Čeká na nahrání" (or "Ve složce"). Back online, the history state turns to "Uloženo" without opening the receipt.

## Notes back to analysis

- **No TDD loop per task.** Without a Swift toolchain the RED→GREEN cycle could not run locally: the acceptance tests were committed first (`024be70`), the app after, and the first real run of all of them is CI. Every catalog key used in Swift was cross-checked against `Localizable.xcstrings` by a script (none missing, none unused).
- **Checkpoint after the tests** was not held as a pause: the orchestrator directed a straight run to push and report.
- **R8, partly.** `VerificationViewModel.confirm()` sends `ReceiptConfirmationRequest` with the reviewed fields and `confirmedAt`; *who* confirmed and *which fields were edited* need user identity and field editing, which come with storage/extraction tickets.
- **R1.** "Papír můžeš vyhodit" appears only on the online Uloženo variant (`SaveOutcome.storedAndUploaded`); the list's waiting state says "papír si nech". Unit- and UI-tested.
- **Design deviations:** system font on Dynamic Type text styles (sizes approximate the canvas: 30 → largeTitle, 28/26 → title, 24 → title2, 19 → title3, 16 → callout, 15 → subheadline, 13 → footnote, 12 → caption); system navigation bar hidden in favour of the design's own back links, which also removes the swipe-back gesture; light appearance forced (`UIUserInterfaceStyle` + `.preferredColorScheme(.light)`) until dark mode is designed; SF Symbols for icons; the scanner and receipt drawings are simple SwiftUI shapes.
- **Amounts and dates** are always formatted Czech-style (`cs_CZ`, Europe/Prague) whatever the phone's region — the receipts are Czech documents.
- **Visual nit (2026-11-26, from the orchestrator's screenshot check):** on `01-ucty` the scanner chip "DS-80W připraven" wraps onto two lines. Left as is (no source changes in the completion step); the likely fix is `.fixedSize()`/`.lineLimit(1)` on the chip text, or letting the header's `ViewThatFits` fall back to the stacked layout sooner. Small follow-up or a UAT item.
- **Open questions above stay open for the operator** (scope check against the issue, iOS 17 floor, Czech-only vs English source, display name / bundle id, the two controls with no behaviour yet, Xcode pin — the pin worked on this run).

- **Rework notes (2026-12-02, implementer):**
  - Language: nothing in the app had to change. The catalog already had complete `en` and `cs`, the development region is `en`, and iOS picks `cs` for a Czech phone and falls back to `en` for anything else. The new tests pin that (key sets equal, `Bundle.preferredLocalizations` for cs/en/de/sk, English R1 wording, UI tests in `en` and `de`).
  - R8: `Confirmer` has one case, `deviceUser`. `recordEdit(of:)` is the hook the field-editing ticket will call; no editing UI exists yet, so it is reached only by tests today.
  - Acceptance 10: the Hotové row falls back to a stacked layout when its text cannot fit side by side (large Dynamic Type), so the one-line badge never overflows the card. Sample "Lidl Česká republika" became "Lidl" to keep that row short like the design's.
  - CI gate: the cancel-in-progress group moved from the workflow to the macOS job, so a handoff-only push (gate says skip) does not cancel a running build of real changes. Please check this on the demonstration push: the earlier run's macOS job must finish, not show "cancelled".

### Analysis, 2026-12-02 — operator decisions after the clean review

The operator answered the open questions and moved should-fix 1–5 into this ticket (issue #9 body updated, section "Change approved by the operator"):
- Language: follow the phone's language, English fallback (resolves the implementer's question and review should-fix 2).
- Minimum iOS 17, display name and bundle id `cz.zajdasoft.DatoReceipt`: confirmed.
- Abbreviations: commonly known ones allowed (`info`, `url`); review should-fix 3 (`ScannerInfo`) is dropped, `docs/workflow.md` to be updated.
- Should-fix 1 (CI gate), 4 (R8 confirmer and edited fields) and 5 (one-line chips, short merchant name) are new Tasks above.
- Not decided yet, leave as is: "Celý sken" and "Připojit skener k síti" without behaviour; design back links vs system navigation and swipe-back.
- PR goes back to draft; implementer and reviewer re-run, reviewer un-drafts again.

- **Dark-mode notes (2026-12-04, implementer):**
  - Palette: the suggested dark values, with two changes. The dark status texts are stepped by lightness: in progress `#8AA9E0` (relative luminance 0.39), success `#82D3A4` (0.54), attention `#F6D58A` (0.69, was `#F0C36B`, which sat at 0.59 next to success). In progress also replaces the suggested `#A8C3EE` (0.54). The weakest text pair is 5.15:1 in dark (white on the accent button) and 5.39:1 in light. Non-text colours not in the suggestion: divider `#262B28`, bottom-bar border `#2B302D`, input border and paper lines `#4A524D`, muted marks `#5E6661`, ready dot `#4CC38A`, disabled fill `#2E3431`.
  - The accent is split into `accent` (button fill, white text on it) and `accentText` (links, back links, tint), as the suggestion separated them.
  - The literal-colour check (`ThemeUsageTests`) reads the app sources through `#filePath` from the simulator. It fails rather than passes silently if it finds fewer than 11 files. If the runner's simulator cannot read the checkout, the same regex can move to a workflow step.
  - The light palette is unchanged from the design. Its status texts are close in lightness (luminance 0.07–0.11), as the design has them; only dark was asked to step them.
  - CI pins unchanged (Xcode 16.4 on `macos-15`), as instructed.

### Analysis, 2026-12-04 — UAT on the phone

The operator installed build 0.1.0 (5) from TestFlight (built from `feat/11-testflight`, stacked on this branch) and asked for dark mode in this PR ("it is almost midnight"). Issue #9 body updated ("Change approved by the operator (2026-12-04, UAT on TestFlight)", acceptance 11). After this rework is green and reviewed, `feat/9-ios-skeleton` is merged into `feat/11-testflight` so a new TestFlight build carries it.

### Analysis, 2026-12-05 — app cut down after the phone UAT

The operator tested builds 5 and 6 on the iPhone and cut the app down: no reading of the receipt (needs a capable model and Dato's ingestion pipeline), just scan/photo → legible? → describe → PDF to OneDrive. Decisions: PDF; file name with underscores and no diacritics; Odstranit deletes locally and on OneDrive; this PR is UI with sample services for the whole flow; real scanner/camera/OneDrive later. Strong requirement on structure: design system, MVVM screens, services separate — code a programmer is happy to edit by hand. PR #12 (#11, TestFlight) is merged into this branch; TestFlight builds come from `testflight/*` branches. Photos and eIDAS: legally a photo and a scan are the same kind of electronic copy (see issue discussion); the user's legibility check applies to both.

- **Rework notes (2026-12-05, implementer):**
  - **Design system as a framework target, not a Swift package.** `apps/ios/DesignSystem` is an XcodeGen `framework` target: the compiler keeps it free of app logic (it cannot see the app's models, view models or services), previews work per file, and the unit-test target links it normally to test the palette. A local Swift package would give the same boundary, but linking its static library into both the app and the test bundle risks two copies of it, and package test targets in an XcodeGen scheme were an extra unknown with CI as the only build signal. The framework is embedded and signed at export; the next `testflight/**` build is the first to carry it, so watch that run.
  - **`ReceiptLibrary`** sits over the six service protocols and holds the rules: trim the description, name the file, compose the PDF, store on the phone as "uploading", upload, record "uploaded" or "waiting"; delete on the remote store first, then on the phone (a remote failure keeps the local copy). View models call it; they never call the store or OneDrive directly.
  - **Scanner protocol:** `scan()` waits for paper and throws `CancellationError` when the screen goes away. The design's "Ukázat, co se stane po vložení" is a sample-only shortcut: it shows only when the scanner also conforms to `SamplePaperFeeding`, which a real scanner will not.
  - **Navigation:** one `AppCoordinator` holds the `NavigationStack` path; view models get it as the `AppNavigation` protocol, so the tests record routes. Skenování is replaced by Je čitelná? (back from there goes to the list, as the design's Zahodit does); Uložit starts over above the list with Uloženo.
  - **Design deviations:** system font on Dynamic Type; SF Symbols for icons (the scan button uses `scanner`); the ⋯ menu and the delete confirmation are the system menu and alert; the history badge for Uloženo on Detail is 12 pt, the canvas uses 14 pt; the receipt in the preview is a drawing until real scans exist. Paper colours stay light in dark mode (a receipt is white paper).
  - **Sample history** is dated relative to launch: "Dnes 18:21" can lie later than the current time, so a receipt saved in the walk sorts below it. Sample only.
  - **TDD, honestly:** the tests were committed first (`579a39c`), but I drafted parts of the services and view models before running them. The non-UI layer was then built and tested locally in Swift 6 mode (Swift 6.2.1 on Linux in a scratch SwiftPM harness with a stand-in for `LocalizedStringResource`; nothing of it is committed): the R1 catalog test was red until the catalog landed, everything else green. The SwiftUI layer met its first compiler on CI and built on the first push.
  - **Should-fix 1 of round 3** is fixed: `ScreenshotBrightness.background(of:)` returns `nil` when the image, the context or the pixel's alpha cannot be read, and `captureScreenshot` then fails the test.
  - Round-3 nits handled in passing: `secondaryText` on `disabledFill` is now a tested text pair; `launchApp` no longer sets `XCUIDevice.appearance`.
  - Debt, not fixed: `ios.yml` still runs `brew install xcodegen` on every build.

- **TestFlight trigger (2026-12-05, implementer).** GitHub allows one `push:` block per workflow and `paths` applies to all its branches, so the filter cannot be dropped for `testflight/**` alone. A job-level `if` cannot see which paths changed without a diff step of its own, and on a brand-new branch at an existing commit that diff is empty too. So the `paths` filter is gone and the trigger lists only `testflight/**`: those branches exist only to ship builds, so every push to one, branch creation included, is meant to upload. `feat/11-testflight` is dropped from the trigger because PR #12 is merged and builds now come from `testflight/**` (Analysis, 2026-12-05). The branch itself still exists on the remote, and pushing to it no longer uploads. `workflow_dispatch` stays and works once the file is on `main`. `docs/workflow.md` and `apps/ios/README.md` say the same.

- **Working-demo notes (2026-12-06, implementer):**
  - **Live vs sample.** `App/AppServices+Live.swift` wires `DocumentCamera`, `ImagePDFComposer`, `FileReceiptStore` (Application Support/Receipts) and `FolderRemoteStore`, with `ComingSoonScanner`. `--sample-services` (which the UI tests always pass) keeps the samples, so CI screenshots stay deterministic. If Application Support cannot be opened, the history falls back to the temporary folder, then to an empty in-memory store. It never falls back to the sample data.
  - **Contract changes.** `ReceiptStore` gains `savePDF(_:of:)` and `pdfFile(of:)`. `RemoteStore` loses `accountName` and gains `folderName`, `needsFolder`, `chooseFolder(_:)` and `status(of:)`; `upload` now throws. `UploadOutcome` is `stored`, `pending` (was `waitingForConnection`) or `unconfirmed`. `UploadState` gains `unconfirmed` ("Ve složce"). `ScannerConnection` gains `notYetSupported`. `ScannedPage` carries `imageFiles: [URL]`: references to JPEGs in the temporary folder, never image bytes, so routes stay light.
  - **Acceptance 19.** `Receipt.supersededRemoteFiles` lists earlier remote files. After a rename or a new scan, the new file is uploaded first. The old files are deleted only when the new one is `uploaded`, or `unconfirmed` (see below). While it is pending, or when the upload failed, they stay. `refreshUploads()` deletes them once a later status says stored. Deleting a receipt deletes its current and its superseded files.
  - **R1 with Files.** `FolderRemoteStore` reads `isUbiquitousItem` and `ubiquitousItemIsUploaded`. If the item is ubiquitous and uploaded, it reports `stored`: "Uloženo. Papír můžeš vyhodit." If it is ubiquitous but not uploaded yet, it reports `pending`, and the Uloženo screen polls every 2 s and turns the message when the upload lands. If the provider does not report these keys, it reports `unconfirmed`: "Uloženo do složky. Nevím, jestli už je na OneDrive. Papír si zatím nech." **Whether the OneDrive File Provider reports `ubiquitousItemIsUploaded` is not known from here.** The demo will show which message appears. If it is always "Uloženo do složky", the provider does not report it, and R1 then needs the OneDrive API (follow-up).
  - **Deviation, flagged for the operator:** with `unconfirmed`, the old file of a renamed receipt is deleted right after the new one is written into the folder. Otherwise, with a provider that never reports, renames would leave every old file on OneDrive. The OneDrive app syncs the write and the delete in the order they happened. If you want strict "only after confirmed", say so; then a rename keeps the old file until the provider confirms, which may be never.
  - **Missing remote files are uploaded again.** The list refreshes every 3 s while it shows. A receipt whose remote file is missing (the first upload failed, e.g. before a folder existed) is uploaded again from its local PDF.
  - **Folder choice.** The first Uložit opens the system folder picker (`.fileImporter`, folders only), with the hint "Při prvním uložení vyber složku na OneDrive…". The bookmark is `.minimalBookmark` in `UserDefaults`, resolved at launch and refreshed when stale. Nastavení → OneDrive → Složka shows "<folder> › Účtenky › rok › měsíc" and offers Vybrat/Změnit. The account row and "Odhlásit" are gone; the Files approach has no account.
  - **Scanner.** Skenovat is grey with "Připravujeme". Nastavení shows "Epson DS-80W · Připravujeme". "Naskenovat další" (Uloženo) and "Naskenovat znovu" (Detail ⋯) become "Vyfotit další" / "Vyfotit znovu" and open the camera, so the demo never lands on a scanner that cannot scan.
  - **Detail** shows the stored PDF with PDFKit (its own pinch zoom). Je čitelná? shows the camera shots, or the drawing for sample captures.
  - **PDF.** One page per shot, A4 width (595 pt) with the shot's proportions. Shots are scaled to at most 2400 px on the long side and saved as JPEG at quality 0.7. The description is the PDF title.
  - **R2.** Index and PDFs are written with `.atomic` (temporary file, then rename), so a power cut leaves the old or the new file. There is no explicit `fsync`.

## Review

(reviewer appends a dated entry per run)

### Review (2026-11-26), round 1 at `011e045`

**Verdict: clean pass, no blockers.** Two preconditions for the orchestrator, which this session could not check because `gh` is not authenticated: R7 (the PR body has to show the screenshots) and the Scope comparison against the issue body.

**Evidence used.** iOS CI run 45691782488 at `cd98eaa` was green: simulator build plus all unit and UI tests. The orchestrator read it through the API. `cd98eaa..011e045` touches only this handoff. Rust CI run 45691782563 was green. Locally on `011e045`: `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings` and `cargo test --workspace` are all green. No `FOUNDATIONAL_PATHS` were touched. I viewed all 8 `ios-screenshots` PNGs against `docs/ui/mobile/*.dc.html`.

**Core rules**
- B1 (tests): pass. The suites are green per CI. The acceptance criteria are covered:
  - Potvrdit gating: `VerificationViewModelTests` (5 cases) and `MainFlowUITests.testConfirmStaysDisabledUntilTheDoubtfulFieldIsReviewed`.
  - Status labels: `ReceiptStatusPresentationTests`.
  - Offline keep-the-paper: `SavedViewModelTests` and the offline UI test.
  - List split and routing: `ReceiptListViewModelTests`.
  - Screenshots of all six screens: the main-flow UI test.
- B2 (handoff and commits): pass.
  - `Status: completed`, and all 9 Tasks are ticked.
  - Every commit in `main..HEAD` maps to a Task. The `.gitignore` change sits in the project Task (`912da63`). `AGENTS.md` and `docs/workflow.md` sit in the docs Task (`b0fab31`).
  - Every changed file is inside Scope.
  - Scope against the issue body: **not checked here** (`gh` is not authenticated). The implementer flagged the same gap in Questions. The orchestrator has to confirm it.
- B3 (secrets): pass. No credentials, tokens or keys. The network password is a `SecureField` value that is never stored, and the provider ignores it. The bundle id is a placeholder.
- B4 (branches and PRs): pass. There is one remote branch `feat/9-ios-skeleton` at `011e045` and one PR (#10). Local `main` equals `origin/main`, and the branch is based on it.

**Project rules**
- R1 (paper goes in the bin): pass.
  - "Papír můžeš vyhodit" exists only in `saved.online.title`. It is reachable only through `SaveOutcome.storedAndUploaded`, which is produced only by `VerificationViewModel.confirm()` after the user has confirmed.
  - Offline shows "Papír si zatím nech". The `storedOnPhone` badge reads "papír si nech".
  - Unit tests and UI tests assert both directions.
  - No text claims the software guarantees the data matches the paper. "Součet položek i DPH sedí" is an arithmetic check, and "ověřeno v ARES" verifies the company number.
- R2 (power-cut-safe writes): not triggered. Nothing is written; the provider is a sample.
- R3 (pure core): not triggered. `crates/receipt-core` is untouched.
- R4 (external things behind a trait): pass. Everything goes through the `ReceiptDataProvider` protocol. Tests use `FakeReceiptDataProvider`, and UI tests use the sample provider.
- R5 (Rust code): not triggered. There is no Rust diff, and fmt/clippy/tests are green.
- R6 (Czech, kind text): pass for the Czech copy. It is verbatim from the design, kind, and never says "chyba". One finding below on non-Czech phones.
- R7 (PR shows a result): **orchestrator to confirm.** The `ios-screenshots` artifact holds all 8 screenshots. The PR body has to show or link them. This session cannot read it.
- R8 (doubtful fields): pass on gating.
  - `canConfirm` requires a loaded receipt and an empty `pendingDoubtfulFields`.
  - `confirm()` guards on `canConfirm`, so it returns `nil` and sends nothing when called early.
  - The doubtful line is highlighted with its reason and is a 44 pt button.
  - The UI test taps a disabled Potvrdit and asserts that nothing is saved.
  - Who confirmed and which fields were edited are not recorded yet. See the debt finding below.
- R9 (scanner protocol): not triggered.

**Acceptance**
- 1 (iOS workflow green): met by run 45691782488.
- 2 (six screens match the design): met. All six screens match the design in layout and copy, with the deviations recorded in Notes back.
- 3 (Potvrdit gating tested): met by unit and UI tests.
- 4 (Rust workflow green): met by run 45691782563.
- 5 (no hard-coded strings): met.
  - Every `Text`, `LocalizedStringResource`, `String(localized:)` and `BackLink` title is a catalog key. A cross-check found 71 keys, none missing and none unused.
  - The only literals that show in views are sample data: merchant names, the network name and the scanner model.
  - The `·`/`:` separators in `ReceiptFormatting` are part of the fixed Czech date format.

**English source, identifiers, comments:** pass, with one abbreviation (below).

**CI workflows**
- Both workflows are path-filtered, have `contents: read`, `concurrency` with cancel-in-progress, timeouts, and one simulator with no matrix.
- `rust.yml` paths match the Cargo workspace members.
- One finding on macOS minutes (below).

**Should fix (not blockers)**
1. **Handoff-only pushes re-run the macOS job.**
   - `ios.yml` uses `pull_request: paths: apps/ios/**`. For `pull_request` events GitHub evaluates the filter against the whole PR diff (base...head), not against the newest push.
   - So every push to PR #10 re-runs the ~4-minute macOS job, billed 10× on GitHub Free. That includes ledger-only pushes: `011e045`, this review commit, and the UAT entries.
   - Possible fix: a cheap Ubuntu gate job that diffs `github.event.before..github.sha` on `synchronize` and skips the macOS job when `apps/ios/**` and `ios.yml` are untouched.
   - Cite: handoff Notes from analysis ("Keep pushes purposeful — macOS minutes are scarce") and the issue #9 technical frame (path-filtered CI).
2. **A phone set to English shows English.**
   - The catalog source language is `en` (`project.yml` `developmentLanguage: en`), so a Czech user whose phone runs in English sees English UI.
   - Cite: R6 ("Flag: text that is not Czech") and `docs/workflow.md` PROJECT_NOTES ("User-facing text is Czech").
   - It is not a blocker because the ticket's frame asked for English source. It is the implementer's open Question. Recommendation: keep English as the *source*, but restrict the bundle's localizations to `cs`, so the app runs in Czech whatever the phone's language. This is the operator's decision.
3. **Abbreviated identifier `ScannerInfo` / `scannerInfo()`.** "Info" is not on the allowed list. Suggested name: `ScannerDetails`. Cite: `docs/workflow.md` PROJECT_NOTES (no abbreviations; allowed list). R5 states the same rule for Rust.
4. **R8 debt needs a ticket.**
   - `ReceiptConfirmationRequest` carries `reviewedFields` and `confirmedAt`, but not who confirmed or which fields were edited.
   - Nothing is recorded today, because the sample provider drops the request, so this is not a violation yet.
   - The storage/extraction ticket that first persists a confirmation must add both. Either confirm that an existing ticket names this, or file one. Cite: R8, `docs/design.md` (Verification).

**Nits**
- `01-ucty`: the scanner chip "DS-80W připraven" wraps to two lines (already in Notes back). The "Čeká na signál · papír si nech" status in Hotové wraps as well. In the design both sit on one line.
- `05-ulozeno*`: the card shows the full legal name wrapped across two lines. The design uses "Hornbach Baumarkt CS". This comes from the sample data, not the layout.
- `VerificationScreen` renders doubts only on line items. A doubt on merchant, date, payment or total would keep Potvrdit disabled with nothing to tap. This fails safe, so R8 still holds. Worth closing when extraction produces such doubts.
- `VerificationScreen` shows a spinner forever when `receiptDetail(id:)` returns `nil`. That is harmless with sample data.
- `ios.yml` runs `brew install xcodegen` on every run. A pinned release binary would be faster and reproducible.
- `docs/workflow.md` already states "iOS 17 minimum" as a parameter, but the floor is still an open Question.

**Looks good.** This is a tidy, well-layered skeleton. View models sit over a single provider protocol, the screens are close to the design, and accessibility is handled throughout (Dynamic Type, combined VoiceOver elements, 44 pt targets). R1 and R8 are enforced in the view model rather than only in the view, and both are covered by unit and UI tests.

### Review (2026-12-03), round 2 at `ea4c501` (rework `4806c08..ea4c501`)

**Verdict: clean pass, no blockers, no security findings.** As instructed, this session does not touch labels, the PR body or draft state. Should-fix 2 below (the PR body's Evidence) has to be done before UAT.

**Evidence used.**
- iOS run 46970865100 at `015b32c`, the last commit that changes code. The gate job "Decide whether iOS changed" succeeded and so did "Simulator build and tests".
- Rust run 46970865027 at `015b32c` succeeded.
- At `ea4c501` (handoff only), iOS run 47091943512: the gate succeeded, "Simulator build and tests" was **skipped**, and the workflow is green. Rust run 47091944022 succeeded.
- For contrast, iOS run 46970194644 at `49f9685` (handoff only, before the gate existed) woke the macOS job.
- I read all check runs myself through `gh api`.
- Locally on `ea4c501`: `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings` and `cargo test --workspace` are all green.
- No `FOUNDATIONAL_PATHS` were touched.
- I viewed the screenshots `01-ucty`, `05-ulozeno`, `05-ulozeno-offline` and `07-receipts-en` from artifact 15653714932.

**Round-1 should-fix items**
- 1 (handoff-only pushes wake macOS): **resolved** by `e3597fa`.
  - The gate diffs `before..head` on `synchronize` and on push to `main`, and the full PR diff otherwise.
  - When it cannot tell what changed (zero sha, missing commit, fork), it runs the macOS job. That is a safe default.
  - It is demonstrated on `ea4c501`.
- 2 (language): **resolved**.
  - `en` and `cs` carry the same complete key set. The development region is `en`.
  - `LocalizationTests` pins cs→cs and en/de/sk→en. The UI tests in `en` and `de` show the English UI.
- 3 (`ScannerInfo`): **dropped by the operator.** `docs/workflow.md` PROJECT_NOTES now reads: "Identifiers may use commonly known abbreviations — … such as `id`, `url`, `info`, … Shortenings made up for the code stay forbidden" (`0f87c77`).
- 4 (R8 who and which fields were edited): **resolved at model level** by `34c6576`.
  - `ReceiptConfirmationRequest` now carries `confirmedBy: Confirmer` (`.deviceUser`), `confirmedAt`, `reviewedFields` and `editedFields`.
  - Two unit tests cover it.
- 5 (one-line chip and badge, short merchant name): **resolved**.
  - On `01-ucty`, "DS-80W připraven" and "Čeká na signál · papír si nech" are each on one line.
  - `05-ulozeno*` show "Hornbach Baumarkt CS".
  - The `ViewThatFits` fallback keeps large Dynamic Type from overflowing the row.

**Core rules**
- B1 (tests): pass.
  - CI is green at the last code commit, and Rust is green locally.
  - New behaviour is tested: `LocalizationTests` (4), two R8 tests in `VerificationViewModelTests`, a short-name assertion, and the English and German UI tests.
- B2 (handoff and commits): pass.
  - `Status: completed`. All five rework Tasks are ticked, and their hashes (`34bc060`, `34c6576`, `e3597fa`, `0f87c77`) match `4806c08..HEAD`.
  - `49f9685`, `015b32c` and `ea4c501` are handoff-only.
  - No commit does work that no Task describes. Every touched file is inside the rework Scope.
  - Handoff and issue agree on the added scope. There is a small presentation gap; see the nits.
- B3 (secrets): pass. Nothing new.
- B4 (branches and PRs): pass. There is one branch, `feat/9-ios-skeleton`, at `ea4c501`, and one PR, #10 (open, draft).

**Project rules**
- R1: pass.
  - The English copy keeps the split. "throw the paper away" appears only on the online title. Offline says "Keep the paper for now", and the badge says "keep the paper".
  - Both are unit-tested in English as well as Czech.
- R2, R3, R5, R9: not triggered. There is no persistence and no Rust or scanner diff. Rust fmt and clippy are green.
- R4: pass. Tests still use `FakeReceiptDataProvider`.
- R6: pass on the copy. The catalog has no "error", "chyba", "fail" or "wrong", and the English is kind. One rule-text finding below.
- R7: should-fix below (the PR body is stale).
- R8: pass.
  - Gating is unchanged.
  - The confirmation now records who, when, the reviewed fields and the edited fields.
  - `recordEdit(of:)` also reviews a doubtful field, and the edit is recorded.

**Acceptance**
- 1: met (run 46970865100).
- 2: met (9 PNGs).
- 3: still met.
- 4: met (runs 46970865027 and 47091944022).
- 5: met. The new view code adds no literals.
- 7: met (unit and UI tests over cs, en, de and sk).
- 8: met (run 47091943512, macOS job skipped and workflow green).
- 9: met (unit tests).
- 10: met (screenshots).

**Rust workflow on a handoff-only push:** acceptable.
- It runs because the `pull_request` paths filter sees the whole PR diff, and that diff adds `rust.yml`.
- It costs about 45 s of Linux time, billed 1×. It stops happening once this PR merges.
- No action is needed.

**Should fix (not blockers)**
1. **R6 still says "Czech only".**
   - `docs/review-rules.md` R6 flags "text that is not Czech". `docs/workflow.md` now says Czech on a Czech phone and English on any other.
   - The rule file is project-owned and outside this ticket's Scope. The operator or cowork should reword R6 to "not in the phone's language (cs, en fallback)" so later reviews don't flag the English catalog.
   - Cite: R6, `docs/workflow.md` PROJECT_NOTES, issue #9 "Change approved by the operator".
2. **The PR body does not show the rework result.**
   - Evidence still cites `cd98eaa` / run 45691782488 and 8 screenshots. The rework changed what the user sees: the one-line chip and badge, the short name and the English UI.
   - "What changed" still says "Czech user-facing text … English source", and it lists should-fix 1–5 as follow-ups although they are now done.
   - Evidence should point at run 46970865100 / artifact 15653714932 (9 PNGs) and the gate demonstration run 47091943512.
   - The orchestrator does this; the reviewer was told not to edit the body. Cite: R7.
3. **A green head no longer proves the iOS code is green.**
   - On `synchronize` the gate looks only at the newest push. If a push that touches iOS goes red and a handoff-only push follows, the PR head shows the workflow green with macOS "skipped".
   - The real signal lives on the last commit that touched `apps/ios/**`. This review read it there (`015b32c`).
   - The operator chose these semantics (acceptance 8), so the cheap fix is one line in `docs/workflow.md`'s CI parameter: "the iOS signal for a PR is the run of its last commit touching `apps/ios/**` or `ios.yml`".
   - Cite: B1, acceptance 8.

**Nits**
- The handoff's `### Acceptance` still lists only 1–5. Criteria 7–10 live in the issue, the rework Tasks and the Analysis note. The issue's numbering skips 6. Cite: B2 (Scope agreement).
- The job-level `concurrency` claim was not exercised. The implementer said a skipped run never cancels a running build, but the `015b32c` run had finished (2026-12-02 21:14) long before `ea4c501` was pushed (2026-12-03 11:02). It is harmless, but unverified.
- `recordEdit(of:)` has no production caller until the field-editing ticket, and `editedFields` is always empty in the app today. This is stated in Notes back. The ticket that adds editing must call it.
- Round-1 nits still open, and out of this rework's scope:
  - Doubts render only on line items.
  - The Kontrola spinner never stops on `nil`.
  - `brew install xcodegen` runs on every build.

**Operator decisions**
- R6 wording (should-fix 1).
- Accept or document the gate's "newest push only" semantics (should-fix 3).
- Still undecided from 2026-12-02, to settle in UAT or later: "Celý sken" and "Připojit skener k síti" have no behaviour, and the design's back links replace system navigation and swipe-back.

**Looks good.** The rework is small and well aimed. The gate fails safe when it cannot see the range. The R8 record is a plain value type the storage ticket can persist as is. The language decision is pinned by tests rather than assumed.

### Review (2026-12-04), round 3 at `9bc86e5` (dark-mode rework `47cbb53..9bc86e5`)

**Verdict: clean pass, no blockers, no security findings.** As instructed, this session does not touch labels, the PR body, draft state or GitHub comments. The PR is still a draft with `status:awaiting-review`. Should-fix 2 below (the PR body's Evidence) has to be done before UAT resumes.

**Evidence used.**
- iOS run 47443150772 at `f1124a7`, the last commit that changes code. I read the job log through `gh api`:
  - Build for testing took 40 s.
  - "Test in light appearance" ran `simctl ui … appearance light` with `-skip-testing:` of the dark walk (4 m 29 s, including a 77 s simulator boot).
  - "Test the six screens in dark appearance" printed `dark` from `simctl ui … appearance` and ran only the dark walk (63 s).
  - The result bundles list every `ThemeTests` case and `ThemeUsageTests`, and the job succeeded, so they passed.
  - The bundles export 16 PNGs: 7 from the light walk, 7 from the dark walk, `05-ulozeno-offline` and `07-receipts-en`.
- Rust run 47443150783 at `f1124a7` succeeded.
- At `9bc86e5` (handoff only), the gate succeeded, "Simulator build and tests" was **skipped**, and Rust succeeded.
- Locally on `9bc86e5`: `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings` and `cargo test --workspace` are all green. No `FOUNDATIONAL_PATHS` were touched.
- Artifact 15899296653:
  - I sampled pixels myself. Every `-dark` PNG has background `(17, 20, 19)` = `#111413` at the left edge and in the status-bar row, and no bright regions (0.00–0.01 of the image above 200/255).
  - Every light PNG has `(245, 246, 243)` = `#F5F6F3`.
  - I viewed the dark contact sheet: all seven screens are dark and legible. The badges are told apart, the scanner and receipt drawings read well, and the disabled Potvrdit with its hint is clear.
- I recomputed every contrast ratio from the hex values in `Theme.swift` with the WCAG formula. Figures are below.

**Acceptance 11**
- Met.
- No forced light mode remains:
  - `INFOPLIST_KEY_UIUserInterfaceStyle` is gone from `project.yml`, and `.preferredColorScheme(.light)` is gone from `RootView`.
  - `grep` finds no `preferredColorScheme`, `UIUserInterfaceStyle`, `overrideUserInterfaceStyle` or `colorScheme` anywhere under `apps/ios`.
- All colours are dynamic:
  - Every `Theme` colour is a `PaletteColor` resolved through a `UIColor { traits in … }` provider.
  - Every palette entry except `onAccent` (white on the accent in both appearances) has its own dark value (`testEveryPaletteColourHasItsOwnDarkVariant`).
  - `testPaletteColoursResolveByAppearance` checks that each colour resolves to its hex.
  - `ThemeUsageTests` fails on a literal `Color(`, `UIColor(` or `.white`/`.black`/… outside `Theme.swift`. It also fails if it finds 10 or fewer files, so it cannot pass silently.
- Screenshots of all six screens in dark mode sit next to the light ones in the artifact.

**Contrast claims (recomputed)**
- All 16 text pairs in `ThemeTests` reach at least 4.5:1 in both appearances.
  - The weakest dark pair is `onAccent` on `accent` at 5.15:1.
  - The weakest light pair is `success` on `successBackground` at 5.39:1.
  - Both match the implementer's note.
- Text pairs used in views but missing from the test:
  - `secondaryText` on `disabledFill` (disabled Potvrdit): 5.93 light, 5.79 dark.
  - `ink` on `attentionBackground` (doubtful line) is tested: 11.70 dark.
- Dark status colours are told apart by lightness. Relative luminance is in progress 0.39, success 0.54 and attention 0.69. The steps are 0.15, and the test asserts more than 0.1.
- Light status colours are not stepped: in progress 0.073, success 0.112, attention 0.105. These are the design's own values, and the implementer flagged them. See the operator decisions.

**Two-pass CI**
- Sound. The build is shared (`build-for-testing` once, then two `test-without-building` runs on the same booted simulator).
- The appearance is set on the device from the host, so it no longer depends on `XCUIDevice.appearance` reaching the device.
- The dark step runs `if: always() && steps.build.outcome == 'success'`, so a red light pass still yields dark screenshots, and the job still fails.
- It cannot pass with light screenshots in the dark pass:
  - `captureScreenshot(…, expectDark: true)` asserts that the background brightness is below 0.25. A light screenshot measures about 0.96 (`#F5F6F3`).
  - The light walk asserts above 0.75, so the reverse fails too.
  - Renaming the dark test also fails: `-skip-testing:` would no longer exclude it, so it would run in the light pass and fail its dark check.
  - The sample point (x = 4 px, half height) is inside the 20 pt padding, and even a card there (`surface`) passes in both appearances.
  - One fail-open path in the helper itself is described in should-fix 1.

**macOS minutes**
- Reasonable. The dark step adds 63 s.
- Job wall time: 8 m 06 s, against 6 m 15 s (`8ed6ab3`, one pass) and 6 m 34 s (`015b32c`). Part of the difference is runner variance (simulator boot and data migration, the "Complete job" step).
- At the 10× macOS multiplier, that is roughly 10–20 billed minutes more per iOS-changing push.
- Handoff-only pushes still skip the job (shown at `9bc86e5`).

**Core rules**
- B1 (tests): pass.
  - The tests came first (`9ffe0c5`, before `35719be`).
  - CI is green at the last code commit, and Rust is green locally.
  - Acceptance 11 is covered by `ThemeTests` (5), `ThemeUsageTests` and the pixel-checked dark walk.
- B2 (handoff and commits): pass.
  - `Status: completed`. Both dark-mode Tasks are ticked, and their hashes (`9ffe0c5`, `35719be`, `67878d9`) match `47cbb53..HEAD`.
  - `8ed6ab3`, `f1124a7` and `9bc86e5` are handoff-only.
  - The `docs/workflow.md` TEST_COMMANDS and `apps/ios/README.md` edits in `67878d9` document the two-pass run that the screenshot Task needs. That is in scope.
  - Handoff and issue agree on acceptance 11.
  - The ledger is append-only: superseded "CI pending" lines are struck through, not deleted.
- B3 (secrets): pass. Nothing new.
- B4 (branches and PRs): pass. There is one branch, `feat/9-ios-skeleton`, at `9bc86e5`, based on `origin/main`, and one PR, #10 (open, draft). `feat/11-testflight` belongs to another ticket.

**Project rules**
- R1, R8: pass, unchanged. No logic or copy changed. The R1 split and the Potvrdit gating are asserted again in the dark walk.
- R2, R3, R4, R5, R9: not triggered. There is no persistence, Rust, scanner or external-service change.
- R6: no new or changed user-facing text. `Localizable.xcstrings` is untouched.
  - Contrast intent: pass. Body text is at least 4.5:1 in both appearances, and status is never colour alone, because every badge carries its text label.
- R7: should-fix 2 below.

**Should fix (not blockers)**
1. **The brightness check fails open on its own error paths.**
   - In `MainFlowUITests.backgroundBrightness(of:)` (`apps/ios/DatoReceiptUITests/MainFlowUITests.swift`), a `nil` `cgImage` returns `-1`.
   - A failed `CGContext` leaves the pixel `[0, 0, 0, 0]`, which gives brightness 0.
   - Both values satisfy the dark assertion (`< 0.25`). If either path ever triggered, the dark walk would pass without measuring anything.
   - Fix: `XCTFail` on either path, or return `nil` and fail there.
   - This run is not affected: I measured the PNGs myself.
   - Cite: acceptance 11, B1 (a test must be able to fail).
2. **The PR body does not show the dark-mode result.**
   - Evidence still cites `015b32c` / run 46970865100 and 9 screenshots. "What changed" does not mention dark mode or the two-pass CI.
   - Evidence should point at run 47443150772 / artifact 15899296653 (16 PNGs, seven of them `-dark`), and ideally show the dark contact sheet.
   - The orchestrator does this, because this session was told not to edit the body. Cite: R7.

**Nits**
- `ThemeTests.textPairs()` lacks `secondaryText` on `disabledFill`, the label of the disabled Potvrdit (5.93 / 5.79 today). Adding it pins the one text pair the operator has to read on Kontrola. Cite: acceptance 11.
- The waiting-step circle (`mutedMark` on `surface`) is 2.82:1 in dark, under the 3:1 that WCAG 1.4.11 asks of informative graphics. The light design value is 2.65:1, so dark is no worse than the design, and the step text carries the state. Input borders are 2.07:1 in dark and 1.60:1 in light, also as designed. Cite: issue #9 technical frame ("contrast as in the design").
- `launchApp` still sets `XCUIDevice.shared.appearance`, which the handoff shows does not reach the device on the runner. It is harmless and may help on a local Mac. One line of comment, or removing it, would stop it from misleading.
- There is no dark screenshot of `05-ulozeno-offline`, the attention-toned variant. Acceptance 11 asks for the six screens, and those are covered. The attention palette is visible in dark on Účtenky and Kontrola.
- Round-1 and round-2 nits still open, and out of scope:
  - Doubts render only on line items.
  - The Kontrola spinner never stops on `nil`.
  - `brew install xcodegen` runs on every build.
  - The handoff `### Acceptance` lists only 1–5.

**Operator decisions**
- Light status colours sit close in lightness (0.07–0.11), as the design has them. Acceptance 11 asks for lightness steps "with the same contrast rules", and only the dark palette meets that. Either accept this, because the badges carry text, or ask for a light step in a follow-up.
- Carried over from round 2:
  - R6 still says "not Czech". It should be reworded to "the phone's language (cs, en fallback)".
  - Document that a green head after a handoff-only push means "skipped", not "built".
  - "Celý sken" and "Připojit skener k síti" have no behaviour, and the design's back links replace system navigation and swipe-back.

**Looks good.** This is a clean dark-mode rework. The palette is one table with light and dark values side by side, and every pair the design relies on is tested. The implementer found the root cause of the light "dark" screenshots with evidence instead of guessing, and the CI change both fixes it and guards against a repeat.

## UAT

(after review)
