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

- [ ] Bundle id `com.zajdasoft.dato.receipt` and Team ID (placeholder until provided) in `project.yml`; #9 tests and CI still green
- [ ] `Info.plist`: `ITSAppUsesNonExemptEncryption = NO`
- [ ] `.github/workflows/testflight.yml`: API key from secrets, archive, export, upload, build number from run number
- [ ] Trigger: manual dispatch + push to this branch (and the agreed test-branch pattern)
- [ ] Docs: `docs/workflow.md`, `apps/ios/README.md`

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
