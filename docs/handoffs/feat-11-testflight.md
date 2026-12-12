# Handoff: TestFlight: build, sign and upload the iOS app from GitHub Actions (#11)

**Branch:** `feat/11-testflight` (stacked on `feat/9-ios-skeleton`; PR base is that branch until #10 merges)
**Issue:** #11 — https://github.com/zajdasoft/dato-receipt/issues/11
**Started:** 2026-12-04
**Status:** in-progress

## Scope (from issue body)

Get the iOS app from GitHub Actions onto the operator's iPhone through TestFlight, so the six screens of #9 can be tried on a real phone before #9 merges.

- Bundle id `cz.zajdasoft.DatoReceipt` → `com.zajdasoft.dato.receipt` (App ID registered with the CarPlay Driving Task capability, approved 2026-12-04); Team ID in `apps/ios/project.yml`.
- Automatic, cloud-managed signing with an App Store Connect API key (role Admin); secrets `APP_STORE_CONNECT_KEY_ID`, `APP_STORE_CONNECT_ISSUER_ID`, `APP_STORE_CONNECT_KEY`. Nothing signing-related committed; key written to the runner only for the job, never printed.
- `.github/workflows/testflight.yml`: macOS, archive for generic iOS device, export App Store ipa, upload to TestFlight; build number from run number; manual dispatch + push to this branch (and an agreed test-branch pattern); never pull_request from forks.
- Internal testing only; `ITSAppUsesNonExemptEncryption = NO`.
- Docs in `docs/workflow.md` and `apps/ios/README.md`.

Out of scope: CarPlay scene/entitlement, App Store submission, external testers, Android.

### Acceptance

1. A TestFlight workflow run on this branch succeeds and the build appears in App Store Connect → TestFlight for `com.zajdasoft.dato.receipt`.
2. The operator installs it via the TestFlight app and clicks through the six screens (UAT).
3. No key material, certificate or profile is committed or printed in any log.
4. The iOS workflow of #9 stays green with the new bundle id.

## Notes from analysis

- **Team ID is not known yet.** The operator is setting up the Apple side right now (App ID with CarPlay, app record in App Store Connect, API key, secrets) and will send the Team ID. Until then put the Team ID where it belongs (`DEVELOPMENT_TEAM` in `project.yml`) as an obvious placeholder `TEAMID_PENDING` and record a Question; the orchestrator fills it in by a commit to this branch when it arrives. Do not guess it.
- **Do not include the CarPlay entitlement in the app yet.** The App ID has the capability; with automatic signing the profile carries it whether or not the app asks for it. Adding `com.apple.developer.carplay-driving-task` comes with the CarPlay ticket.
- **Signing approach:** `xcodebuild archive`/`-exportArchive` with `-allowProvisioningUpdates` and `-authenticationKeyPath/-authenticationKeyID/-authenticationKeyIssuerID`, `CODE_SIGN_STYLE=Automatic`, export method `app-store-connect` (older name `app-store`), destination `upload` or upload the ipa afterwards (`xcrun altool --upload-app` with `--apiKey/--apiIssuer` and the key in `~/.appstoreconnect/private_keys/`, or an equivalent current tool). Pick what works with the pinned Xcode and say why in the handoff. Write the `.p8` from the secret to a temp file with restrictive permissions and delete it in an `always()` step.
- **The TestFlight workflow must not run on pull_request**; it is costly (macOS) and needs secrets. The iOS CI workflow of #9 keeps doing the simulator checks.
- **No Swift toolchain here; `gh` REST works for reading Actions** (`gh api repos/zajdasoft/dato-receipt/actions/runs?branch=feat/11-testflight`, `gh api .../actions/runs/<id>/jobs`, logs via `gh api .../actions/jobs/<id>/logs`). You may trigger the workflow with `gh api -X POST repos/zajdasoft/dato-receipt/actions/workflows/testflight.yml/dispatches -f ref=feat/11-testflight` once the file exists on this branch — note that GitHub only allows dispatch for workflows present on the default branch, so rely on the push trigger for this branch. Do not run the upload before the operator confirms the Apple side and the Team ID are in place.
- Rules: English source; B3 (no secrets); `docs/workflow.md` conventions. PR base is `feat/9-ios-skeleton`.

## Tasks

- [x] Bundle id `com.zajdasoft.dato.receipt` and Team ID (placeholder until provided) in `project.yml`; #9 tests and CI still green — Team ID `7Q9KG56GU6` in `c260fb6`; iOS CI green on `af52f25` (run 47409618363) — written in `f63c310` (Team ID `TEAMID_PENDING`); stays open until the ios.yml run on PR #12 is green and the real Team ID is in
- [x] `Info.plist`: `ITSAppUsesNonExemptEncryption = NO` — `066ad9b` (partial `DatoReceipt/Info.plist` merged into the generated one; checked by `AppIdentityTests` and by the archive check step)
- [x] `.github/workflows/testflight.yml`: API key from secrets, archive, export, upload, build number from run number — `926c3ab` (written and actionlint-clean; not yet run against Apple — see Acceptance 1)
- [x] Trigger: manual dispatch + push to this branch (and the agreed test-branch pattern) — `testflight/**` added in `a4fb1cb` — dispatch + push to `feat/11-testflight` (paths `apps/ios/**`, the workflow) in `926c3ab`; test-branch pattern open, see Questions
- [x] Docs: `docs/workflow.md`, `apps/ios/README.md` — `dc02a46`

Upload not yet run: waiting for the Team ID and the operator's go (2026-12-04).

CI on `1d670b7` (2026-12-04): iOS run 47402008531 (`pull_request`, PR #12) green — simulator build and all tests including the three `AppIdentityTests` with bundle id `com.zajdasoft.dato.receipt` and the merged Info.plist; TestFlight run 47401993520 (`push`) green — preflight posted the "TestFlight upload skipped" notice for `TEAMID_PENDING`, upload job skipped. Task 1 now waits only for the real Team ID.

- [x] Placeholder app icon (scope addition approved 2026-12-04) — test `2589983`, catalog `78de549`, archive check `a4fb1cb`
- Trigger pattern `testflight/**` + `feat/11-testflight` and the archive icon check — `a4fb1cb`


Runs after the Team ID push `c260fb6` (2026-12-04):
- TestFlight run 47405373264 (build 2): preflight green; **archive failed** — API key authentication worked, but automatic signing at archive time wanted an iOS App Development profile: `Communication with Apple failed: Your team has no devices from which to generate a provisioning profile` / `No profiles for 'com.zajdasoft.dato.receipt' were found`. Fix attempt 1 `8a9bc3c`: archive with `CODE_SIGNING_ALLOWED=NO`, sign for distribution only in `-exportArchive` (cloud-managed distribution certificate, App Store profile, no device needed). This supersedes the development-certificate risk noted below.
- iOS run 47405379125 (`c260fb6`): **simulator job failed** on `MainFlowUITests.testAnyOtherLanguageFallsBackToEnglish()`. Root cause from the `ios-xcresult` artifact (TestIssues): `Failed to terminate com.zajdasoft.dato.receipt:4524: Failed to terminate com.zajdasoft.dato.receipt:0` after 62 s inside `XCUIApplication.launch()` — XCTest could not stop the instance left by the previous UI test. No assertion of the test failed; all unit, localization, icon and identity tests passed. Simulator/XCTest flake, not localization; the test is left unchanged and re-checked on the next run.
- iOS run 47407439038 (`862e863`): green (macOS job skipped — no `apps/ios` change).
- TestFlight run 47407429081 (build 3): archive and cloud signing **worked**; the export reached App Store Connect and **validation rejected** it: (1) `Invalid bundle. No orientations were specified in the com.zajdasoft.dato.receipt bundle.` (2) `SDK version issue. This app was built with the iOS 18.5 SDK. iOS and iPadOS apps must be built with the iOS 26 SDK or later, included in Xcode 26 or later`. Fix attempt 2 (last, approved by the coordinator): test `b1b67b2`, plain `UISupportedInterfaceOrientations` = portrait `5444fb6` (iPhone-only was already `TARGETED_DEVICE_FAMILY 1`), Xcode 26.3 in both workflows + simulator on the iOS 26 runtime `2dede15`.
- TestFlight run 47408159842 (build 4, `83e0a5b`): Xcode 26.3 / SDK 26.2 cleared the SDK error; validation still rejected: `Invalid bundle. The “UIInterfaceOrientationPortrait” orientations were provided for the UISupportedInterfaceOrientations Info.plist key in the com.zajdasoft.dato.receipt bundle, but you need to include all of the “UIInterfaceOrientationPortrait,UIInterfaceOrientationPortraitUpsideDown,UIInterfaceOrientationLandscapeLeft,UIInterfaceOrientationLandscapeRight” orientations to support iPad multitasking.`
- iOS run 47408172824 (`83e0a5b`, Xcode 26.3, iOS 26.2 simulator): failed on exactly one of 33 tests — `testTheAppIsIPhoneOnlyInPortrait()`: `XCTAssertEqual failed: ("Optional([1, 2])") is not equal to ("Optional([1])")` (read from the `ios-xcresult` artifact). All UI tests passed; the earlier "Failed to terminate" flake did not recur. Root cause of both: XcodeGen's iOS application target preset sets `TARGETED_DEVICE_FAMILY 1,2` on the target, overriding the project-level `"1"`.
- Fix attempt 3 (approved by the coordinator for this error only): `TARGETED_DEVICE_FAMILY "1"` + `SUPPORTS_MACCATALYST NO` on the app target `dfcc133`; `UIRequiresFullScreen` not added, since the family was not [1]. Archive check prints `UIDeviceFamily` and fails unless `[1]`; ios.yml prints the xcresult `testFailures` on failure `bb0374f`.
- **TestFlight run 47409607939 (build 5, `af52f25`): success.** Archive check: `com.zajdasoft.dato.receipt 0.1.0 (5), ITSAppUsesNonExemptEncryption=false, icon=AppIcon, orientation=UIInterfaceOrientationPortrait, SDK=26.2, UIDeviceFamily=[1]`. Export log: `Upload succeeded.` / `Uploaded package is processing.` / `Uploaded DatoReceipt` / `** EXPORT SUCCEEDED **` — App Store Connect accepted the package. One App Store Connect warning, not blocking: from April 2027 builds need the iOS 27 SDK (Xcode 27).
- **iOS run 47409618363 (`af52f25`): success** — simulator build and all tests on Xcode 26.3 / iOS 26 simulator, including `testTheAppIsIPhoneOnlyInPortrait()`.
- Acceptance 3 check (2026-12-04): the saved logs of TestFlight runs 2–5 and the iOS runs contain no key material; the key ID shows masked (`AuthKey_***.p8`).
- Waiting for the operator to confirm build 5 in App Store Connect → TestFlight (Acceptance 1) and to install it (Acceptance 2, UAT). Status stays `in-progress` until then.

Merge of #9's dark-mode rework (2026-12-04, coordinator; operator asked for dark mode during UAT on the phone): `origin/feat/9-ios-skeleton` at `018ec11` (review-clean, PR #10 ready-for-uat) merged into this branch with a merge commit (no rebase, no force). Conflict resolutions:
- `.github/workflows/ios.yml`: #9's version (build-for-testing, light pass with `simctl ui … appearance light`, dark walk alone with `appearance dark`, both result bundles exported/uploaded; gate job unchanged) plus #11's Xcode 26.3 pin, iOS 26 simulator selection (iPhone 17, else 16) and the failure-only test-summary step, now looping over `Light.xcresult` and `Dark.xcresult`.
- `apps/ios/project.yml`: #11's version (bundle id, Team ID, target-level iPhone-only, plain portrait, AppIcon, `Info.plist`) minus `INFOPLIST_KEY_UIUserInterfaceStyle: Light` (#9: no forced appearance).
- `docs/workflow.md`, `apps/ios/README.md`: #9's two-pass test command and dark-walk note on #11's iPhone 17 / Xcode 26 line; the TestFlight notes kept.
- Semantic conflict outside the textual ones: #11's `AppIdentityTests` asserted `UIUserInterfaceStyle == Light`; now asserts it is absent (`testTheGeneratedInfoPlistSurvivesTheMergeAndForcesNoAppearance`).
The merge push touches `apps/ios`, so it starts TestFlight build 6 and the simulator CI.
- **TestFlight run 47445240955 (build 6, merge `4232112`): success.** Archive check `com.zajdasoft.dato.receipt 0.1.0 (6), ITSAppUsesNonExemptEncryption=false, icon=AppIcon, orientation=UIInterfaceOrientationPortrait, SDK=26.2, UIDeviceFamily=[1]`; `Upload succeeded.` / `Uploaded package is processing.` / `** EXPORT SUCCEEDED **` — accepted by App Store Connect (same iOS 27 SDK warning for April 2027). No key material in the log.
- **iOS run 47445246990 (`4232112`): success** on Xcode 26.3, iOS 26.2 simulator (iPhone 16; the image has no iPhone 17 on iOS 26): build-for-testing, light pass, dark pass (`simctl ui … appearance` printed `dark`) with #9's in-test brightness check passing. Re-measured from the `ios-screenshots` artifact: the seven dark screenshots have median brightness 0.07–0.12, the light ones 0.96.
- Waiting for the operator: build 6 in TestFlight, UAT on the phone (dark mode included). Status stays `in-progress`.

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

- Q (2026-12-04): Team ID? `DEVELOPMENT_TEAM: TEAMID_PENDING` in `apps/ios/project.yml` (project-level `settings.base`). Replacing it with the 10-character Team ID in a commit touching `apps/ios/**` is what starts the first upload (see Notes back).
  - A (2026-12-04, operator, issue #11 "Change approved by the operator"): `7Q9KG56GU6`. Apple side complete: App ID `com.zajdasoft.dato.receipt` with CarPlay Driving Task, app record "Dato Účtenky", Admin API key, the three repository secrets.
- Q (2026-12-04): Which test-branch pattern was agreed for the push trigger? Nothing in the issue or handoff names one, so only `feat/11-testflight` is in `on.push.branches`. Proposal: `testflight/**`. Note that after #11 merges the branch name is dead and only manual dispatch (from `main`) remains.
  - A (2026-12-04, operator, issue #11): `testflight/**` plus `feat/11-testflight`.
- Q (2026-12-04): **App icon.** The app has none (`ASSETCATALOG_COMPILER_APPICON_NAME: ""`, no asset catalog). App Store Connect rejects uploads without an iPhone app icon (`Missing required icon file … 120x120`, `Missing Info.plist value … CFBundleIconName`), TestFlight included, so Acceptance 1 most likely fails at the upload step until an icon is added. An icon is a design asset and outside this ticket's Scope; not added. Needs a decision: a placeholder icon on this branch (scope addition) or a separate ticket ahead of the upload.
  - A (2026-12-04, operator, issue #11): approved scope addition — placeholder icon (white receipt with a check mark on accent green `#1F5F4F`, 1024 px) in an `AppIcon` asset catalog on this branch; to be replaced by the final icon later.

## Commit log

- `078725a` test(ios): app identity tests for #11 (failing) — bundle id and ITSAppUsesNonExemptEncryption asserted on Bundle.main; run by ios.yml on PR #12
- `f63c310` feat(ios): bundle id com.zajdasoft.dato.receipt, automatic signing, team placeholder
- `066ad9b` feat(ios): declare ITSAppUsesNonExemptEncryption = NO
- `926c3ab` ci(ios): TestFlight workflow: archive, sign with the API key, upload
- `dc02a46` docs(ios): TestFlight workflow, bundle id and the secrets it needs
- `1d670b7` chore(handoff): #11 tasks, questions and notes; upload pending Team ID
- `81175c1` chore(handoff): #11 CI evidence for the bundle id and the placeholder guard
- `2589983` test(ios): the built app carries the AppIcon (failing)
- `78de549` feat(ios): placeholder app icon in an AppIcon asset catalog
- `a4fb1cb` ci(ios): TestFlight on testflight/** too; check the archived app's icon
- `21208e1` chore(handoff): #11 operator answers recorded; icon and trigger ticked
- `c260fb6` feat(ios): Team ID 7Q9KG56GU6
- `8a9bc3c` fix(ci): archive unsigned; sign for distribution only at export
- `862e863` chore(handoff): #11 TestFlight run 2 failure and fix attempt 1
- `b1b67b2` test(ios): the app declares iPhone-only and portrait (failing)
- `5444fb6` fix(ios): declare portrait in the plain UISupportedInterfaceOrientations
- `2dede15` ci(ios): build with Xcode 26.3 in the TestFlight and simulator workflows
- `83e0a5b` chore(handoff): #11 runs 2-3, UI-test flake root cause, fix attempt 2
- `dfcc133` fix(ios): iPhone-only on the app target, not only at project level
- `bb0374f` ci(ios): show failing tests from the result bundle; check the device family
- `af52f25` chore(handoff): #11 run 4 and iOS run on 83e0a5b, fix attempt 3
- `4ac451c` chore(handoff): #11 first TestFlight upload succeeded (build 5)
- `4232112` Merge feat/9-ios-skeleton (dark mode) into feat/11-testflight — conflict resolutions in the ledger above; also renames/repoints `AppIdentityTests` to no forced appearance

## Notes back to analysis

- **Signing/upload choice (2026-12-04).** `xcodebuild archive` + `xcodebuild -exportArchive` with `-allowProvisioningUpdates -authenticationKeyPath/-ID/-IssuerID`, export options `method app-store-connect`, `destination upload`, `signingStyle automatic`, `manageAppVersionAndBuildNumber false`, `testFlightInternalTestingOnly true`. With `destination upload` the export step uploads through the same API key, so no altool/Transporter step and no `~/.appstoreconnect/private_keys` copy; all of this is supported by the pinned Xcode 16.4 (`app-store-connect` is the 15.3+ name). Unverified until the first run.
- **Placeholder guard.** A Linux `preflight` job reads `DEVELOPMENT_TEAM` from `project.yml`: `TEAMID_PENDING` → notice, `ready=false`, macOS job skipped, run green; malformed Team ID or a missing secret → named error. So pushes before the Team ID arrives cost one short Linux job and upload nothing.
- ~~**Known risk: development certificates.**~~ — superseded 2026-12-04: the archive is unsigned since `8a9bc3c`, no development certificate is created.
  - **Known risk: development certificates.** Automatic signing at archive time on a fresh runner may make Xcode create a new Apple Development certificate on each run (the private key dies with the runner). If App Store Connect starts refusing with a certificate limit, revoke the stale CI-created development certificates in the developer portal; a lasting fix (archive unsigned and sign only at export, or a stored certificate) would be its own ticket.
- **ios.yml does run on PR #12.** Its `pull_request` trigger has a paths filter but no branches filter, so a PR against `feat/9-ios-skeleton` that touches `apps/ios/**` runs it too; the `AppIdentityTests` there are this ticket's evidence for Acceptance 4.
- **Build number = run number** of `testflight.yml`. Preflight-only runs also consume numbers (harmless, still increasing). Renaming/re-creating the workflow resets the counter and would collide with uploaded builds unless `MARKETING_VERSION` is bumped.
- Test bundles renamed to `com.zajdasoft.dato.receipt.tests` / `.uitests` and `bundleIdPrefix` to `com.zajdasoft` to follow the new App ID (no signing impact; they are not archived).
- Scope additions beyond the issue, all approved on #11: placeholder app icon; Xcode 26.3 in **both** workflows (ios.yml's pin moved from 16.4, simulator now iOS 26 / iPhone 17 or 16); plain `UISupportedInterfaceOrientations` and target-level `TARGETED_DEVICE_FAMILY "1"` / `SUPPORTS_MACCATALYST NO` (the project-level `"1"` from #9 never reached the app — XcodeGen preset). The ios.yml failure-summary step is new too.
- Signing as it ended up: archive **unsigned** (`CODE_SIGNING_ALLOWED=NO`), sign for distribution only in `-exportArchive` (cloud-managed distribution certificate). Signing at archive time needs a development profile and so a registered device.
- Debt to ticket: April 2027 needs the iOS 27 SDK (Xcode 27); `actions/checkout@v4` runs on deprecated Node 20; the `Failed to terminate` UI-test flake seen once on Xcode 16.4 (run 47405379125).
- `.claude/review-rules.core.md` / `.claude/workflow.config.md` are not in this repository (canon lives in `zajdasoft/ops`); built to `docs/review-rules.md` and `docs/workflow.md`.

## Review

(reviewer appends a dated entry per run)

## UAT

(after review)
