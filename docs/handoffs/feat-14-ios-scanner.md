# Handoff: iOS: scan with the real DS-80W through the Rust protocol (UniFFI) (#14)

**Branch:** `feat/14-ios-scanner` (stacked on `feat/9-ios-skeleton`; PR base is that branch)
**Issue:** #14 — https://github.com/zajdasoft/dato-receipt/issues/14
**Started:** 2026-12-06
**Status:** in-progress

## Scope (from issue body)

Make Skenovat in the iOS app scan with the real Epson DS-80W for the operator's demo (deadline 2026-12-07), reusing `crates/scanner-escl2` through UniFFI: bridge built into an XCFramework on CI; a real `ScannerService` chosen in `App/` (samples stay for UI tests); scanning off the main actor with waiting → scanning → result and cancel; connection by manually joining the scanner's `DIRECT-…` Wi-Fi, address `192.168.223.1` editable in Nastavení; `NSLocalNetworkUsageDescription` cs/en; Skenovat shows reachable / not reachable; Nastavení → Diagnostika skeneru with the last session's recording (image data stripped) and error, shareable; TestFlight from a `testflight/*` branch. Out of scope: automatic Wi-Fi joining, USB, other models, Android.

### Acceptance

1. CI builds the XCFramework and the app; all tests green.
2. On the operator's iPhone joined to `DIRECT-…`: scan a receipt, it appears on Je čitelná?, the flow saves it to OneDrive (UAT).
3. Scanner not reachable: the button and the Scan screen say so and what to do.
4. A failed scan leaves a shareable diagnostic recording.

## Notes from analysis

- **Time-boxed:** the operator demos tomorrow. Prefer the simplest robust path; every hardware fix costs a ~40 min TestFlight round trip. Make diagnostics good from the first build — the first real scan is also the first real test of `scanner-escl2` on hardware (#2 UAT never ran).
- **UniFFI:** pick the current UniFFI version that supports proc-macros (`#[uniffi::export]`) and Swift 6 bindings; a thin `crates/scanner-ffi` crate keeps `scanner-escl2` free of FFI concerns. Build with `cargo build --release --target aarch64-apple-ios` / `aarch64-apple-ios-sim` on the macOS runner (rustup targets), `uniffi-bindgen` (library mode) for Swift, `xcodebuild -create-xcframework`. Put it in a script (`apps/ios/scripts/build-scanner-ffi.sh`) run by both `ios.yml` and `testflight.yml` before XcodeGen; the gate in `ios.yml` must also treat `crates/**` changes as iOS changes now. Generated Swift and the XCFramework stay out of git (built in CI), unless XcodeGen needs a placeholder.
- **Session behaviour:** the Rust `Scanner` session polls the feeder; expose a blocking `scan` run on a background task with cancellation (a cancel flag checked between polls), plus `capabilities`. Return image bytes and the page size; the app turns them into the `ScannedPage` file the PDF composer already uses (no bytes in `Route`).
- **Recording:** reuse `RecordingTransport` from #2; strip `IMG` payloads before saving; keep the last session's file in the app's caches; share via `ShareLink`.
- **Swift 6 strict concurrency** with generated bindings: mark/wrap as needed; keep the bridge behind `ScannerService` so views and view models never see FFI types.
- Rules: English source; Czech/English strings; R4 (behind protocols, fakes in tests); R9 (no SANE code); no secrets.
- `gh api` REST works for CI runs/logs/artifacts. Normal pushes only.

## Tasks

- [ ] UniFFI bridge crate with Rust tests
- [ ] Build script + CI (both workflows; gate includes `crates/**`)
- [ ] Real `ScannerService` over the bridge, cancellable, errors mapped to kind cs/en messages
- [ ] Scan screen states; Skenovat button reflects reachability
- [ ] Nastavení: scanner address; Diagnostika skeneru (recording + error, share)
- [ ] `NSLocalNetworkUsageDescription` cs/en
- [ ] Tests (fake scanner, recorded exchange); CI green; TestFlight build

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
