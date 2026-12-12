# Handoff: demo — find the scanner by itself, folder template, one storage (#21)

**Branch:** `feat/21-demo-connect` (stacked on `feat/16-storage-providers`, PR #17)
**Issue:** #21 — https://github.com/zajdasoft/dato-receipt/issues/21
**Pull request:** #22 (draft) — https://github.com/zajdasoft/dato-receipt/pull/22
**Started:** 2026-12-06
**Status:** completed

**Deadline:** a TestFlight build the operator can install tonight; demo is 2026-12-07. Keep it small and safe. The scan path that works in build 12 must not regress.

## Scope (from the issue)

1. **Scanner discovery.** Try these in order: the last good address, then `192.168.223.1`, then a sweep of the local subnets (`bridge100` when the phone is the hotspot, `en0`, other interfaces from `getifaddrs`, capped at a /24) on TCP 1865. Confirm with an ESC/I-2 session, then remember the address. Manual address override stays in Nastavení, "automaticky" by default. No entitlements.
2. **Folder template per storage.** Default `Účtenky/{YYYY}/{MM}`; tokens `{YYYY}`, `{MM}`, `{M}`; validation (not empty, no `..`, no leading `/`, no empty segment). Show the real path on Uloženo and in the detail.
3. **Nastavení → Úložiště as a single choice** with a checkmark. OneDrive sign-in and sign-out go on a separate row.

## Tasks

- [x] Failing tests: `a717129`
  - Discovery: fake link plus fake interface list. Cover the order, first answer wins, cancellation, the /24 cap, and that the hotspot /28 sweeps `.1`–`.14` minus the phone's own address.
  - Template expansion and validation.
  - Storage single-choice view model.
- [x] `ScannerDiscovery` service behind a protocol (R4). `8da0cf9` Network interfaces come through a small protocol (real `getifaddrs` implementation plus a fake). `NetworkScanner` uses discovery when the address is "automatic". It remembers the last good address and still honours a manual override.
- [x] `NSLocalNetworkUsageDescription` (cs/en, `project.yml` + `InfoPlist.strings`): covers the hotspot and any Wi-Fi. `540c515`
- [x] Folder template: replace the hard-coded `rootFolder` in `ReceiptFileNameBuilder`. Each storage provider gets a template setting, and the providers and labels use the expanded folders. `b7ae621`
- [x] Nastavení: template field under Úložiště, the single-choice UI, "Adresa: automaticky" with an override. cs and en strings. `58732c6` (docs `9b5c3b2`)
- [x] Screenshots light and dark for the changed Nastavení and Uloženo screens. Checked from the `ios-screenshots` artifact of run 47673540122 (head `15a1f7b`; every UI test passed there). Nastavení (`07-nastaveni`, `-onedrive`, `-sablona`, each with `-dark`): single choice with checkmark, sign-in/out on its own card, Složka field with token help, real path under it, "Adresa: automaticky / Skener jsem našel na …". Uloženo (`05-ulozeno`, `-dark`, `-sablona`, `-v-telefonu`): real path, operator template expands to `OneDrive › Accounting › 2026 › invoices › 12 › accepted`; on-phone still says keep the paper (R1). Cosmetic only: in `07-nastaveni-sablona` the large title overlaps the status-bar clock, because the screenshot was taken while the scroll was still settling. That is a capture artifact, not a layout bug, so left alone.
- [x] CI green. Tell cowork the head SHA; cowork pushes `testflight/*`. Green on `f665432` (iOS job 146164455456, 2026-12-06 17:07Z). Commits after it touch only this handoff.

## Notes

- The operator's template is `Accounting/{YYYY}/invoices/{MM}/accepted`. Month folders are assumed two-digit (`{MM}`). `{M}` exists in case they are not.
- Sweep tuning: about 300 ms connect timeout, around 32 in parallel. The hotspot /28 should finish well under a second, a /24 in a few seconds.
- Do not touch the ESC/I-2 session logic or the Rust crates.
- No attribution trailers or footers anywhere (operator rule).

## Questions
Q (2026-12-06): The checkpoint after the failing tests was folded into the deadline instruction (tests through to green CI tonight); the tests are listed in the commit for review.
Q (2026-12-06, resumed run): Operator scope note: the scanner joining the phone's hotspot is no longer the target. Discovery stays as implemented (last address, Direct, subnet sweep); nothing more is added for the hotspot. The hotspot wording already shipped (`Wi-Fi nebo hotspot`, `NSLocalNetworkUsageDescription`) is left as is.
Q (2026-12-12, review fixes): The brief for this run listed "an unknown `{…}` token reported as an error", but issue #21's review-fix scope only asks for tokens in any letter case. Choice: I followed the issue, so case-insensitive tokens are in and the unknown-token refusal is out. A typo such as `{YYY}` is still kept as a literal folder name. If wanted, that is a small follow-up.
Q (2026-12-12, review fixes): The brief said "full sweep on Skenovat or an explicit retry", and the issue says "on screen appear and on Skenovat". Choice: I followed the issue. Zkusit znovu on the scan screen runs a scan, so it sweeps anyway. Saving or clearing the address in Nastavení also searches in full, because the user just changed where to look.
Q (2026-12-12, review fixes): A `.` folder segment was allowed by the 2026-12-06 decision. It ends in a period, which OneDrive refuses, so it is now refused too (superseding that one line of Decisions). A stored template that no longer passes falls back to the standard one, as any invalid stored template already did.
Q (2026-12-12, review fixes): The new template messages say "úložiště ho nepřijme" / "the storage doesn't accept it", not "OneDrive". The rule also applies to the on-phone folder, where naming OneDrive would confuse.

## CI log

- 2026-12-06 `bba7fff`: iOS job cancelled (superseded by the `15a1f7b` push).
- 2026-12-06 `15a1f7b`: iOS job failed: 221/222 light tests passed and the dark walk passed. Failure: `SampleServicesTests.testTheSampleScannerKeepsAnEditedAddress`. This build-12 test expected an emptied address field to keep the last typed address; under this ticket an empty field means automatic (Decisions), and `SampleScanner`/`NetworkScanner` agree. The test was stale, not the code, so it is fixed in `621d13c`. The `FlowUITests` folder-field change in `15a1f7b` passed.
- 2026-12-06 `f665432`: iOS job success (light suite and dark walk).
- 2026-12-12 `b96dea1` (merge of `feat/16-storage-providers`): iOS run 49011370904 success (https://github.com/zajdasoft/dato-receipt/actions/runs/49011370904).
- 2026-12-12 `94c72f9` (review fixes): iOS run 49014170409 success on the first push (https://github.com/zajdasoft/dato-receipt/actions/runs/49014170409), artifact `ios-screenshots` 16634177318. No Swift toolchain in this session, so CI was the only Swift build.
- 2026-12-12 `c763789` (merge of `feat/16-storage-providers` at `8e505a5`, #16 fix rounds 2 and 3): iOS run 49022379627 success, light suite and dark walk (https://github.com/zajdasoft/dato-receipt/actions/runs/49022379627). The merge had no conflicts and needed no test fixes. Rust fmt, clippy and test are green locally. Checked the interaction: `remoteFile` takes the expanded template folder (#21), and #16's kept-taken names (own superseded files plus queued deletes) are filtered by that folder, so `_2` is counted per expanded path. A correction after a template change lands in the new folder under its plain name.

## Decisions (implementer, 2026-12-06)

- Confirmation by ESC/I-2 is the scan's own session: discovery only finds an address that answers on 1865; `NetworkScanner` remembers it once `open()` succeeds. No extra open/finish round trip before the scan (the DS-80W already needs a 1 s settle after a bare TCP probe, kept).
- Keys: `scanner.address` (build 12's address in use) now holds the last good address, so after the update every phone starts in automatic mode and tries its old address first; the typed override is a new key `scanner.manualAddress`. Empty field = automatic.
- Timeouts: 800 ms for the remembered and Direct addresses, 300 ms per sweep address, 32 in parallel.
- Sweep leaves out `lo*`, `pdp_ip*` (cellular), `utun*`, `ipsec*` (VPN), loopback and 169.254/16; duplicates and the phone's own addresses are skipped.
- A scan reuses the answer of a connection check in flight rather than searching again; a scan while `connection == .connected` skips the search (build-12 path unchanged).
- Template: a `.` segment is allowed (only `..` refused, as specified); whitespace-only segments count as empty. A receipt corrected after the template changed is stored under the new template (old file deleted as before).
- Single choice: tapping a row chooses; sign-in/out is a second card with one row per provider that needs sign-in (also in the first-save question). Accessibility ids kept (`storage.choose.*`, `storage.inUse.*`, `storage.signIn.*`, `storage.signOut.*`).
- Texts changed beyond the template/address rows because they became wrong: `scan.wifiNote`, `scan.problem.notReachable`, `scan.problem.connectionLost` (no longer DIRECT-only), `storage.onThisPhone.summary` (no hard-coded Účtenky), `settings.storage.location` (now the real path), `settings.scanner.connection` ("Wi-Fi nebo hotspot").

## UAT

- **Findings, build 13 (TestFlight), operator's iPhone** — relayed by the session that built the stack; confirmed by the operator in the design session 2026-12-12 ("ano zapiš"):
  1. The first save needs a loading indicator.
  2. The list shows "Čeká na nahrání" both for no signal and for signed out of OneDrive; the two states are to be told apart.
  3. The delete prompt says "z OneDrive" even for the on-phone folder.
  Under the feature freeze (session record `docs/sessions/2026-12-12-ios-stack.md`) these are recorded, not fixed here; the operator decides where they go.
- **Build-13 findings 1–3: resolved by #16** (2026-12-12, implementer). All three were fixed on `feat/16-storage-providers` in `20b0552` (saving shows progress; "Čeká na přihlášení" with Přihlásit apart from "Čeká na nahrání"; the delete prompt names the receipt's storage, or the phone only). Its iOS CI run 49008462003 was green. They reached this branch with merge `b96dea1`, and run 49011370904 on that merge is green. They were not redone here; UAT re-checks them on the next TestFlight build.

## Review fixes (operator, 2026-12-12, design session)

Scope added to issue #21 ("Change approved by the operator (2026-12-12, design session, review fixes)"); findings in § Review (2026-12-12). Tests first. First merge `feat/16-storage-providers` into this branch (merge commit).

- [x] Merge `origin/feat/16-storage-providers`; CI green. Merge `b96dea1` (base head `6391525`). Conflicts kept both sides: Detail shows the folder path (#21) above Přihlásit (#16), new receipts take the provider's template (#21) and skip names pending remote delete (#16), and the notYetSupported settings test went with #14's removal. Rust fmt/clippy/test green locally. iOS run 49011370904 green.
- [x] Failing tests first: `76accec`
- [x] Hotspot wording gone from every text (cs/en, `NSLocalNetworkUsageDescription`) — test over both localizations — `37639ff` (`LocalizationTests.testNoTextMentionsTheHotspot`: both String Catalogs, both `InfoPlist.strings`, and the built Info.plist)
- [x] Template validation refuses `: * ? " < > | \` and segments ending in space or period (`FolderTemplate.swift`) — tests — `f7dbde9`. The message names the character, or says the name ends in a space or period.
- [x] Tokens case-insensitive — test — `f7dbde9`
- [x] Sweep back-off: remembered + Direct every 5 s; full sweep on appear and Skenovat, otherwise at most every 60 s — test — `94c72f9` (`NetworkScannerTests.testWithNoScannerThePeriodicCheckSweepsAtMostOnceAMinute`, `testAppearingAndSkenovatSweepAtOnce`)
- [x] Verify unit tests never sweep the network (`ServiceChoice` from #14). Verified, nothing to change: the sweep exists only in `AppServices.live` (`NetworkScannerDiscovery` over `BridgeScannerLink` + `SystemNetworkInterfaces`). `ServiceChoice` picks the sample services whenever `XCTestConfigurationFilePath` is set (the unit-test host) or `--sample-services` is passed (every UI test, `UITestCase.launchApp`), and `SampleServicesTests.testTheUnitTestHostRunsOnTheSampleServicesSoNoTestTouchesTheNetwork` asserts it. The unit tests build `NetworkScanner`/`NetworkScannerDiscovery` only over `FakeScannerLink` and `FakeNetworkInterfaces`. The review's R4 finding was fixed by #14 (`6e53b47`).
- [x] Commit log complete; PR body shows results of the current run (R7). The PR body now links run 49014170409 and its `ios-screenshots` artifact. No footer was written; the proxy may append "Generated by" when the body is PATCHed, and the operator's brief for this run accepts that (it supersedes the no-footer item).
- [x] CI green; Status completed. iOS run 49014170409 on `94c72f9` is green (light suite and dark walk). Every new test is in its result bundle. Screenshots checked, light and dark: `07-nastaveni`/`-dark` show "Wi-Fi" under Epson DS-80W, `02-skenovani`/`-dark` show "Skener najdu sám na jeho Wi-Fi DIRECT-… i na Wi-Fi, na které je s telefonem.", and `07-nastaveni-sablona-znak` (new, light) shows `Accounting/{YYYY}/12:30` refused with "Složka nemůže obsahovat znak „:“, úložiště ho v názvu nepřijme. Smaž ho nebo ho nahraď jiným." The large title overlaps the clock there, the same scroll-settle capture artifact as `07-nastaveni-sablona`.

## Resolution (2026-12-12)

Design session record: `docs/sessions/2026-12-12-ios-stack.md` (PR #29). Operator: "ano, dej to tam.."

- The implementer's Decisions (2026-12-06) are confirmed.
- Acceptance 1 changed in the issue body: scanner and phone on the same Wi-Fi; the app confirms storage (no paper message).

## Commit log

- `a717129` test(ios): scanner discovery, folder template, single storage choice (#21, failing)
- `8da0cf9` feat(ios): find the scanner by itself on Direct, hotspot or shared Wi-Fi
- `540c515` feat(ios): local network wording covers any Wi-Fi and the hotspot
- `b7ae621` feat(ios): folder template per storage provider
- `58732c6` feat(ios): Nastavení - one storage, its folder, the scanner found by itself
- `9b5c3b2` docs(ios): folder template and scanner discovery in the README and provider docs
- `bba7fff` chore(handoff): #21 tasks ticked, decisions logged, CI pending
- `15a1f7b` test(ios): bring the folder field into view before placing the cursor
- `621d13c` test(ios): an empty address field on the sample scanner means automatic
- `f665432` chore(handoff): #21 screenshots checked, stale sample-scanner test fixed, CI log
- Commits recorded late (review B2 nit, 2026-12-12): `97c1035`, `b918b16`, `64ec386` (handoff); `9bfd7e4`, `ce95293` (operator's merges up the stack); `0105256` (build-13 UAT findings), `63fd3c0` (reviewer findings), `0006b6d` (review-fix scope)
- `b96dea1` chore: merge feat/16-storage-providers into feat/21-demo-connect
- `76accec` test(ios): review fixes for #21 - OneDrive folder names, any-case tokens, sweep back-off, no hotspot text (failing)
- `37639ff` fix(ios): no text mentions the iPhone hotspot any more
- `f7dbde9` fix(ios): folder template refuses what OneDrive refuses; tokens in any letter case
- `94c72f9` fix(ios): with no scanner, the subnet sweep runs at most once a minute
- `5699401` chore(handoff): #21 review fixes done, base merged, CI pending
- `c763789` chore: merge feat/16-storage-providers into feat/21-demo-connect (base head `8e505a5`; clean, CI run 49022379627 green)

## Notes back to cowork

- Green head for TestFlight: `f665432` (the iOS code is the same at the branch head; later commits are handoff-only). `testflight/*` was not pushed; that is cowork's step.
- The build-12 address test was stale after the "empty field = automatic" decision; fixed in the test, no app change.
- Hotspot is no longer the target (operator). Discovery still sweeps `bridge100` when present. That is harmless, but if the hotspot is dropped for good, a later ticket could remove the hotspot mention from `settings.scanner.connection` and `NSLocalNetworkUsageDescription`.
- The `07-nastaveni-sablona` screenshot catches the large title mid-collapse. A later ticket could make the screen walk wait for scrolling to settle before taking it.
- On hardware only (UAT): discovery on Direct and on shared Wi-Fi, and that a phone updated from build 12 finds the scanner on its old address first.
- Review fixes (2026-12-12): green head for TestFlight is `94c72f9` (run 49014170409). Later commits touch only this handoff. `testflight/*` was not pushed.
- On hardware (UAT): with the scanner off, the list should show "Nepřipojen" within about 2 s of the 5 s checks (known addresses only). With the scanner switched on later on a shared Wi-Fi, it is found within 60 s on the list, or at once on Skenovat or by reopening the screen.
- Still open from the review: a scan tapped while a sweep is running waits for that sweep (not in this scope). A mistyped token such as `{YYY}` stays a literal folder name (see Questions). The screen walk's scroll-settle capture is still not ticketed.
- A template saved in build 13 with a character now refused falls back to `Účtenky/{YYYY}/{MM}` until it is corrected in Nastavení.

## Review (2026-12-12)

Reviewer, head `0105256`, diff against base `feat/16-storage-providers` (after today's merges `9bfd7e4`, `ce95293`). Under the feature freeze: review only, no un-draft, no merge (operator, session record `docs/sessions/2026-12-12-ios-stack.md`). Verdict: **no blockers**.

### Gate
- Status `completed`. Every Task is ticked with commits that are on the branch (`a717129`, `8da0cf9`, `540c515`, `b7ae621`, `58732c6`, `9b5c3b2`, `15a1f7b`, `621d13c`). The remaining commits are handoff-only (`97c1035`, `bba7fff`, `f665432`, `b918b16`, `64ec386`, `0105256`) or the operator's merges up the stack. There is no unstated scope.
- Scope: the handoff matches the issue. Acceptance 1 was changed in the issue on 2026-12-12 and is recorded under Resolution. Every touched file is under `apps/ios/` or this handoff. Nothing touches FOUNDATIONAL_PATHS or the Rust crates.
- Acceptance 1–5 are covered by the diff. 1–4 involve hardware or OneDrive and are UAT items. Acceptance 6 is covered by `ScannerDiscoveryTests` (order, first answer wins, cancellation, /24 cap, /28 without the phone, excluded interfaces), `FolderTemplateTests` and `StorageChoiceViewModelTests`.

### Core rules
- **B1 — pass.** iOS: the "Simulator build and tests" job of run 48972683666 is green at `ce95293`, with the light suite and the dark walk. `apps/` at `ce95293` is identical to the head; the head run skipped iOS because only the handoff changed. Rust (no Rust in the diff): `cargo test --workspace` passes 137 tests. The two `scanner-ffi` socket tests first failed on a sandbox bind refusal (EPERM) and passed outside the sandbox. `cargo fmt --check` and `cargo clippy -D warnings` are clean.
- **B2 — pass**, with a ledger nit: the Commit log section is missing `97c1035`, `b918b16`, `64ec386`, `0105256` and the two merges.
- **B3 — pass.** The diff adds no credentials, tokens or keys.
- **B4 — pass.** There is one branch and one PR (#22) for #21, and no direct commits to `main`.

### Project rules
- **R1 — pass.** The lifecycle and confirmation are unchanged. The template changes only `RemoteFile.folder`. The on-phone provider still never confirms an off-phone copy. Per the operator, the paper message is not assessed.
- **R2 — pass.** No new write of receipt data. The template and addresses are settings in UserDefaults, and the receipt's folder is fixed at save through the existing store path.
- **R3, R5, R8, R9 — n/a.** No Rust, core or extraction change.
- **R4 — finding (should fix, debt ticket needed).** Discovery (`ScannerDiscovery`) and interfaces (`NetworkInterfaceList`) are behind protocols, and the unit tests use `FakeScannerLink` and `FakeNetworkInterfaces`. However, the unit-test bundle is hosted by the app (`apps/ios/project.yml:89-95`, `bundle.unit-test` depending on `DatoReceipt`, so XcodeGen sets TEST_HOST). The host app starts on live services unless `--sample-services` is passed (`apps/ios/DatoReceipt/App/DatoReceiptApp.swift:14-21`). Its first screen runs `keepScannerStatusFresh` (`apps/ios/DatoReceipt/Screens/Receipts/ReceiptsViewModel.swift:83-87`). So, inferred from the configuration rather than seen in a log, the unit-test run reaches the real network: build 12 probed `192.168.223.1`, and this diff now also sweeps the runner's own /24 on port 1865 every cycle (`apps/ios/DatoReceipt/Services/Scanner/NetworkScanner.swift:143`). The live host is pre-existing debt, but this diff widens what the tests reach. No ticket exists, so one is needed.
- **R6 — pass.** The new and changed strings are complete in cs and en, never say "chyba"/"error", and the template problems say what to change. Unticketed debt: the hotspot is no longer the target (operator, 2026-12-06), but `scan.problem.notReachable` still tells the user to "zapni hotspot iPhonu" as a remedy. `scan.wifiNote`, `settings.scanner.addressHint.automatic`, `settings.scanner.connection` and `NSLocalNetworkUsageDescription` (`apps/ios/project.yml:81`, both `InfoPlist.strings`) also still mention the hotspot. A follow-up ticket is needed; it is not to be fixed in this PR.
- **R7 — finding (should fix).** The PR #22 body shows no result (only Closes / Stacked / Handoff). The screenshots exist only in the handoff's reference to the artifact of run 47673540122 (`15a1f7b`), which predates today's merges. The body should link or embed the `ios-screenshots` of run 48972683666.

### Focus points (operator)
- **Subnet sweep — pass.** Port 1865 is `scanner_escl2::DEFAULT_PORT`, added through `scanner_address`. Wider than /24 is cut to the phone's /24, and /31 and /32 sweep nothing (`NetworkScannerDiscovery.swift:78-87`). Timeouts are 300 ms per sweep address and 800 ms for the remembered and Direct addresses. Parallelism is 32, bounded by refilling the task group. The sweep skips `lo*`, `pdp_ip*`, `utun*`, `ipsec*`, 127/8 and 169.254/16, plus the phone's own addresses and repeats. Cancellation is checked before each probe and after each answer. In-flight blocking connects finish within their timeout.
- **Address persistence — pass, as decided.** `scanner.address` is the last good address and is written only after `open()` succeeds in automatic mode. `scanner.manualAddress` holds the override, and an empty field means automatic. A build-12 user's typed address becomes the remembered one.
- **Folder-template validation — pass against the issue's list** (empty, `..`, leading `/`, empty or blank segment; `.` allowed as decided). `{MM}` is replaced before `{M}`. An invalid stored template falls back to the standard one.

### For the operator (no rule fits; not findings)
- **Sweep cadence.** With no scanner answering, every 5 s check on the receipts list and in Nastavení now costs about 1.6 s of known-address probes plus a full sweep (about 250 TCP connects per /24 subnet), repeated for as long as the screen is open (`ReceiptsViewModel.swift:83-87`, `SettingsViewModel.swift:72-77`, `NetworkScanner.swift:131-160`). This may matter for battery and on managed Wi-Fi. A scan tapped during a sweep waits for it, because the detached check does not follow the scan's cancellation.
- **Template characters OneDrive refuses.** `: * ? " < > | \` and segments that end in a space or a period pass validation (`FolderTemplate.swift:17-33`). OneDrive would probably answer such a path with a 4xx. That becomes `OneDriveError.unexpectedStatus` (`OneDriveProvider.swift:76-78`), which `ReceiptLibrary` swallows into "pending" (`ReceiptLibrary.swift:147,166-170`). The receipt then stays "Čeká na nahrání" forever, because its folder is fixed at save. This is related to UAT finding 2. R1 holds, since nothing reaches `.stored`.
- **Typo tokens.** A token typed in the wrong case, such as `{yyyy}`, is kept as a literal folder name without a hint (`FolderTemplate.swift:36-44`).
- Build-13 UAT findings 1–3 are recorded above and were not re-assessed. The screenshot-settle follow-up from "Notes back to cowork" has no ticket yet.

### Nits
- The PR body ends with a "Generated by Claude Code" footer, against the no-footer rule in Notes.
- See B2 above for the Commit log gaps.

## Review (2026-12-12, round 2)

Reviewer, head `94234ea`. Diff reviewed against `origin/feat/16-storage-providers` at `6391525` (the commit merged in `b96dea1`), not the moving tip. Under the feature freeze the PR stays a draft and its body is unchanged. Verdict: **clean pass, no blockers**.

### Gate
- Status is `completed`. Every review-fix Task is ticked with commits on the branch: merge `b96dea1`, then `76accec` (failing tests), `37639ff`, `f7dbde9` and `94c72f9`. The commits after those are handoff-only (`5699401`, `94234ea`).
- The Commit log now lists every commit, including the late ones from round 1. `94234ea` is missing only because it is the commit that marks the handoff completed. The round-1 B2 nit is closed.
- Scope: the handoff's Review fixes section matches issue #21's "Change approved … review fixes" scope and its added acceptance 3–6.
- Every file the fixes touch is under `apps/ios/`, apart from this handoff. `git diff --name-only 6391525 HEAD` shows nothing outside `apps/ios/` and `docs/handoffs/`, so nothing in FOUNDATIONAL_PATHS and no Rust changed.

### Merge `b96dea1`
- **Pass.** Both sides are kept whole. The set of added and removed lines in `0006b6d..b96dea1` is identical to #16's own change (`d9b38a8..6391525`), and the set in `6391525..b96dea1` is identical to #21's own change (`d9b38a8..0006b6d`). So the conflict resolutions dropped nothing from either side.
- **Detail:** the folder path (#21) sits above #16's Přihlásit row, `waitsForSignIn` and the storage-named `deleteMessage`.
- **`ReceiptLibrary.remoteFile`:** it takes the provider's template (#21) and skips names in `store.pendingRemoteDeletes` (#16's delete queue).
- **`SettingsViewModelTests`:** the `notYetSupported` test is dropped along with #14's removal of that state.
- **Screenshots:** `05-ulozeno-sablona` shows "Uloženo na OneDrive. Sken je v telefonu i v úložišti." with the template path and no paper message. `06-detail` shows the path under Uloženo.

### Core rules
- **B1 — pass.** iOS run 49014170409 on `94c72f9` is success: the "Simulator build and tests" job, light suite and dark walk. The head `94234ea` changes only the handoff, so its iOS job was skipped by design. Locally, `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -D warnings` are clean, and `cargo test --workspace` is all green.
- **B2 — pass.** No unstated scope. The full sweep after saving or clearing the address goes slightly beyond the issue's wording ("on screen appear and on Skenovat"). It is surfaced in Questions, and that is the right process.
- **B3 — pass.** No credentials, tokens or keys.
- **B4 — pass.** One branch and one PR (#22). Nothing was committed to `main`.

### Project rules
- **R1 — pass.** The fixes do not touch the lifecycle or the confirmation. "Stored" still comes only from #16's per-version confirmation, which arrived intact through the merge. A template refused under the new rules only changes where new receipts go. Receipts already saved keep their folder.
- **R2 — pass.** No new write of receipt data. `lastSweep` is in memory, and the template is a UserDefaults setting as before.
- **R3, R5, R8, R9 — n/a.** No Rust, core, extraction or confirmation change.
- **R4 — pass. The round-1 finding is closed.** #14's `ServiceChoice` (`DatoReceiptApp.swift`, `XCTestConfigurationFilePath`) puts the unit-test host on the sample services, and every UI test passes `--sample-services`. `SampleScanner.checkConnection` is a no-op. `NetworkScannerDiscovery` runs only in `AppServices.live`. The new tests use only `FakeScannerLink`, `FakeNetworkInterfaces` and a hand-moved `TestClock`.
- **R6 — pass.** The rewording is complete in cs and en, and `LocalizationTests.testNoTextMentionsTheHotspot` covers both catalogs, both `InfoPlist.strings` and the built Info.plist. The two new template messages (`…problem.character %@`, `…problem.folderEnding`) are Czech, do not say "chyba", name the character or the ending, and say what to do. "Úložiště" is right, because the rule also covers the on-phone folder. The round-1 R6 debt (hotspot text) is closed. `apps/ios/README.md:153` still mentions `bridge…` in the developer description of the sweep. That is accurate, since discovery still sweeps it, and it is not user-facing.
- **R7 — pass. The round-1 finding is closed.** The PR body links run 49014170409 and its `ios-screenshots` artifact 16634177318. I opened the artifact and checked it:
  - `07-nastaveni-sablona-znak`: `Accounting/{YYYY}/12:30` is refused with the „:“ message, and the saved path stays `OneDrive › Účtenky › 2026 › 12`.
  - `07-nastaveni`: the scanner row reads "Wi-Fi".
  - `02-skenovani-dark`: the new wording, with no hotspot.
  - `05-ulozeno-sablona` and `06-detail`: as described under Merge.

### Review fixes (focus)
- **Hotspot wording (`37639ff`) — pass.** `scan.problem.notReachable`, `scan.wifiNote`, `settings.scanner.addressHint.automatic`, `settings.scanner.connection` and `NSLocalNetworkUsageDescription` are all reworded (`project.yml` and both `InfoPlist.strings`). No "hotspot" or "osobní" is left in any catalog, strings file or `project.yml`.
- **OneDrive-refused characters (`f7dbde9`) — pass.** In `FolderTemplate.swift`:
  - `: * ? " < > | \` are refused, and the error names the first one typed.
  - A segment ending in a space or a period is refused. The check runs on the raw template, which is correct, because a token always expands to digits.
  - The order of checks (empty, `..`, leading `/`, empty segment, character, ending) keeps the existing messages.
  - The tests cover every character, endings inside and at the end, `.` as a segment, and periods and spaces inside a name being kept.
- **Case-insensitive tokens (`f7dbde9`) — pass.** `.caseInsensitive` is used on all three replacements, and `{MM}` is still replaced before `{M}`, so `{mm}` and `{Mm}` pad and `{m}` does not. Tests use `{yyyy}`, `{Yyyy}`, `{mM}`, `{m}` and `{mm}`.
- **Sweep back-off (`94c72f9`) — pass.**
  - `ScannerSearch.full` on the first loop pass of the receipts list and of Nastavení, then `.periodic`.
  - `sweepsNetworks` allows a periodic sweep only after 60 s or more since `lastSweep`.
  - `scan()` with no answer records `lastSweep` and sweeps in full.
  - A manual address never sweeps.
  - `find(…, sweepingNetworks: false)` asks only the remembered and Direct addresses.
  - `NetworkScannerTests` covers it: the sweep count stays 1 across 5–59 s, becomes 2 at 60 s and stays 2 at 65 s. Appear and Skenovat sweep at once, and a found scanner gets one probe per periodic check.
  - `lastSweep` is also set when the remembered address answers before any sweep. That can only delay a later sweep, never add one, which is harmless.

### Implementer's choices for the operator (Questions; no rule is breached, so these are not findings)
- **Unknown tokens stay literal.** This follows the issue, which asks only for case-insensitivity. `{YYY}` becomes a folder named `{YYY}`. OneDrive accepts braces, so nothing gets stuck. It is a small follow-up if wanted.
- **Sweep triggers.** Appear, Skenovat, and saving or clearing the address in Nastavení. The last one is beyond the issue's wording, but it is user-triggered and so bounded by taps. Zkusit znovu runs a scan, so it sweeps too.
- **`.` segment refused.** This follows directly from the issue's added rule (a segment ending in a period), so it is consistent with the contract even though it supersedes one line of the confirmed 2026-12-06 Decisions. The fallback is the existing behaviour in `StorageProviderRegistry.swift:26,39`: a stored template that no longer parses becomes `.standard`. The user is not told. Nastavení simply shows `Účtenky/{YYYY}/{MM}` again. That affects a build-13 user only if they saved a template with `.`, a refused character, or a trailing space or period. Worth one look in UAT.
- **"Úložiště" wording.** Correct for both providers (see R6).

### Still open (unchanged, recorded by the implementer)
- A scan tapped during a sweep waits for it.
- The screen walk's scroll-settle capture is not ticketed. It still shows in `07-nastaveni-sablona-znak`, where the large title overlaps the clock.
- The build-13 UAT findings 1–3 are re-checked in UAT on the next TestFlight build.

### Nits
- None with a rule behind them.
