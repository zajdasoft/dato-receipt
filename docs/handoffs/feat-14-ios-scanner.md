# Handoff: iOS: scan with the real DS-80W through the Rust protocol (UniFFI) (#14)

**Branch:** `feat/14-ios-scanner` (stacked on `feat/9-ios-skeleton`; PR base is that branch)
**Issue:** #14 — https://github.com/zajdasoft/dato-receipt/issues/14
**Started:** 2026-12-06
**Status:** completed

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

- [x] UniFFI bridge crate with Rust tests — `859785f` (tests, failing), `57f51b4`
- [x] Build script + CI (both workflows; gate includes `crates/**`) — `dd35fd6`
- [x] Real `ScannerService` over the bridge, cancellable, errors mapped to kind cs/en messages — `4817483`
- [x] Scan screen states; Skenovat button reflects reachability — `4817483`
- [x] Nastavení: scanner address; Diagnostika skeneru (recording + error, share) — `4817483`
- [x] `NSLocalNetworkUsageDescription` cs/en — `dd35fd6`
- [x] Tests (fake scanner, recorded exchange); CI green; TestFlight build — tests in `859785f`, `57f51b4`, `4817483`; CI green on `4817483` (first round); TestFlight is started by pushing the head to a `testflight/*` branch (orchestrator)

### Review fixes (operator, 2026-12-12, design session)

Scope added to issue #14 ("Change approved by the operator (2026-12-12)"); findings in § Review (2026-12-12). Tests first.

- [x] S1: failed `close()` sends FIN once — test on the failure path, then fix (`crates/scanner-escl2/src/session.rs` close/Drop) — `693ea08`
- [x] S2: reconnect drops the dead session without blocking on FIN; cancel interrupts — fake with a timeout, then fix (`crates/scanner-ffi/src/session.rs` reconnect path) — `bfcc7fe`
- [x] S3: test for a BUSY reply carrying data bytes (drain before BUSY); note in this handoff that BusyRetry also covers IMG and CAN (refs #28) — `66dec1e`; note in § Review fixes notes
- [x] S4: busy beyond retries → busy message, not "another device" (`crates/scanner-ffi/src/problem.rs`, `ScanProblem+Message.swift`, `apps/scan-cli/src/lib.rs`), cs/en, tests — `29b7486`
- [x] Unit tests on sample services: the test host never probes the network — `6e53b47`
- [x] One `scanner_address`; remove `ScannerConnection.notYetSupported`; one STAT-busy knob in the fake (tests keep their intent) — `44ed1b3`, `28234d9`, `66dec1e`
- [x] Commit log complete; PR body shows results (R7); no "Generated by" footer — `0197f31`; PR body edited 2026-12-12
- [x] CI green — on `0197f31`: Rust run 48997062932 success (https://github.com/zajdasoft/dato-receipt/actions/runs/48997062932); iOS run 48997062921 success, bridge, simulator build, light tests, dark walk, `ios-screenshots` artifact (https://github.com/zajdasoft/dato-receipt/actions/runs/48997062921)

### Round-2 findings (design session, 2026-12-12)

Round 2 of the review (§ Review (2026-12-12, round 2)) passed clean with S7 and nits. Under the operator's "udělejeme postupně A i B - ať to máme čisté..." they are fixed here rather than ticketed. Tests first.

- [x] S7a: Zrušit interrupts a `connect_scanner` already in progress (`crates/scanner-ffi/src/session.rs` ~231) — test with a fake whose connect blocks — ~~**stopped 2026-12-12**, needs more than shutting down the socket; see Questions~~ — answered (B) in Questions, done `067b6a5`
- [x] S7b: FIN on drop is a single best-effort attempt, not BusyRetry (`crates/scanner-escl2/src/session.rs` ~349-355) — test — `d214f5b`
- [x] S7c: a connection lost during `scan()` or after the last reconnect is abandoned, so `finish()` does not send FIN to a dead connection (`crates/scanner-ffi/src/session.rs` ~218, ~236, ~260-263) — fake with a timeout — `e40e0d4`
- [x] Nits: commit log hash for `7a3911d`; strike the stale paragraphs (former lines 108, 140-142); PR body `## What changed` up to date (`abandon`, BUSY wait decided) — this commit; PR body edited 2026-12-12
- [x] CI green — on `7b2ae05`: Rust run 48999600640 success (https://github.com/zajdasoft/dato-receipt/actions/runs/48999600640); iOS run 48999600637 success (https://github.com/zajdasoft/dato-receipt/actions/runs/48999600637)

## Resolution (2026-12-12)

Design session record: `docs/sessions/2026-12-12-ios-stack.md` (PR #29). Review findings fixed here (Tasks › Review fixes). BUSY while waiting for paper: the app keeps waiting until the user cancels, unchanged — operator: "nevím, co je vhodnější, nebo proč to mám rozhodnout já? nevidím do toho protokolu skoro vůbec" (a technical matter, settled by the ticket as written).

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

- Q (2026-12-06): The implementer canon asks for a user checkpoint after the failing integration tests. Under the time box (demo 2026-12-07) and the launching instruction to carry on to a green CI, the implementer continued without stopping; the tests are `crates/scanner-ffi/tests/session.rs` (`859785f`) for review after the fact.
- Q (2026-12-06): iOS RED could not be observed locally (no Xcode on Linux); the Swift tests and the code they test landed together in `4817483` and run first on the macOS CI.
- Q (2026-12-12): Removing `ScannerConnection.notYetSupported` (approved scope) deletes four tests whose only subject was that case; they cannot compile without it: `DetailViewModelTests.testWithoutAScannerTheReceiptIsPhotographedAgain`, `DoneViewModelTests.testWithoutAScannerTheNextReceiptIsAPhoto`, `ReceiptsViewModelTests.testWhileTheScannerIsNotSupportedScanIsDisabledAndSaysComingSoon`, `SettingsViewModelTests.testAScannerNotYetSupportedSaysComingSoon`. With the case went the dead photo fallback on Detail and Done ("Vyfotit znovu"/"Vyfotit další", their `camera`, `scanner` and `photoFailed`), `ReceiptsViewModel.canScan` and four strings. The approved UI (`docs/ui/mobile/`) shows Vyfotit only on the list, which stays. No other test was deleted.
- Q (2026-12-12, round 2): **S7a stopped** on the launching rule ("if it needs anything beyond closing/shutting down the socket from the cancel path, stop and report"). `connect_scanner` has two phases:
  1. **The TCP connect itself** (`TcpStream::connect_timeout`, up to 5 s). It has no socket the cancel path could shut down until it returns, so shutting down the socket cannot interrupt it. Interrupting it needs one of these:
     - a non-blocking connect polled against the cancel flag (a new dependency such as `socket2`, or platform calls);
     - running the connect on a helper thread that `wait_for_paper` stops waiting for on cancel, leaving the thread to finish on its own.
  2. **Lock, INFO and CAPA** (replies up to 30 s each). This phase can be interrupted by shutting down the socket: keep a `try_clone` of the `TcpStream` in the session, and let `cancel` call `shutdown(Both)`, so the blocked read fails at once. Testing it needs a seam the fakes don't have yet, such as a "connection" whose interrupt handle `cancel` can reach. This adds plumbing to `Source`/`Transport`.
  A (2026-12-12, design session): (B) both phases, with no new dependency — the TCP connect runs on a helper thread that the wait abandons on cancel (the thread finishes on its own within the 5 s connect timeout and drops its socket); lock/INFO/CAPA are interrupted by `shutdown(Both)` on a `try_clone` of the stream reachable from cancel. Add the interrupt seam to the fakes and test both phases. Settled in the design session as a technical matter (the operator decides product, not protocol internals).

  Choice for the design session: (A) phase 2 only, by shutdown, with phase 1 still up to 5 s uninterruptible; (B) both phases, with one of the phase-1 mechanisms above; (C) leave it and ticket it. Nothing for S7a is built.
- Q (2026-12-12): S4 changes one existing assertion: `scanner_reports_keep_their_kind` now expects `SessionError::Busy` → `ScannerProblem::StillBusy` (was `Busy`). That is the approved change; `LockRefused`/`Refused` still map to `Busy`.

## Commit log

- `859785f` test(scanner-ffi): integration tests for #14 (failing)
- `57f51b4` feat(scanner-ffi): UniFFI session, reachability and recording without images
- `dd35fd6` ci(ios): build the scanner bridge into an XCFramework before XcodeGen
- `4817483` feat(ios): scan with the DS-80W over its Wi-Fi through the Rust bridge
- `17e0c06` chore(handoff): #14 tasks ticked, implementation notes, CI pending
- `9bd5a22` chore(handoff): #14 CI green, mark completed
- `2b8585d` fix(scanner-escl2): read the feeder state from the STAT data block and keep replies in step
- `9ed3ef5` fix(ios): stop after a scan problem with Zkusit znovu; never probe during a session
- `480b101` chore(handoff): #14 UAT finding 2026-12-06 fixed, CI pending
- `663b9de` chore(handoff): #14 UAT fix CI green
- `efa0c85` fix(scanner): treat #nrdBUSY as wait-and-ask-again; reconnect while waiting for paper
- `d8c3599` fix(ios): leave the scanner a second after a connection check before scanning
- chore(handoff): #14 UAT finding 2026-12-06 #2 fixed, CI pending (this commit)
- chore: merge feat/9-ios-skeleton (with main) into feat/14-ios-scanner (2026-12-12, see below)

- `e7b2f75` chore(handoff): #14 UAT finding 2026-12-06 #2 fixed, CI pending (the "this commit" above)
- `3f54da3` chore: merge feat/9-ios-skeleton (with main) into feat/14-ios-scanner, unify BUSY handling (the merge above)
- `34c1ab4` chore: merge feat/9-ios-skeleton into feat/14-ios-scanner
- `1b040dc` chore(handoff): reviewer findings #14
- `7ae2762` chore(handoff): #14 review fixes scope 2026-12-12
- `693ea08` fix(scanner-escl2): a failed close sends FIN once, not again on drop
- `bfcc7fe` fix(scanner-ffi): reconnect gives up the lost session without FIN, so cancel is not held up
- `66dec1e` test(scanner-escl2): BUSY replies carrying data are drained before the retry (#28); one STAT-busy knob in the fake
- `29b7486` fix(scanner): a scanner that stays busy says it is busy, not that another device uses it
- `44ed1b3` refactor(scanner-escl2): one scanner_address in network, used by the bridge and scan-cli
- `6e53b47` fix(ios): the unit-test host runs on the sample services, so no test probes the network
- `28234d9` refactor(ios): remove the dead ScannerConnection.notYetSupported and its photo fallback
- `0197f31` chore(handoff): #14 review fixes done, CI pending
- `7a3911d` chore(handoff): #14 review fixes CI green
- `8a43ab2` chore(handoff): reviewer findings #14 (round 2)
- `8836c40` chore(handoff): #14 round-2 findings to fix
- `d214f5b` fix(scanner-escl2): FIN on drop is one best-effort attempt, without busy retries
- `e40e0d4` fix(scanner-ffi): a connection lost during the scan or after the last reconnect gets no FIN
- `7b2ae05` chore(handoff): #14 round-2 fixes, S7a stopped, CI pending
- `8b07708` chore(handoff): #14 round-2 CI green
- `07f8ce2` chore(handoff): #14 S7a answered
- `067b6a5` fix(scanner-ffi): cancel interrupts a connect in progress (helper-thread connect, socket shutdown while greeting)
- `30572de` chore(handoff): #14 S7a done, CI pending
- chore(handoff): #14 S7a CI green (this commit)

UAT fix commits under acceptance 2 (review nit): `2b8585d`, `9ed3ef5`, `efa0c85`, `d8c3599` — see § UAT.

### 2026-12-12 — main merged in (USB transport #23 / PR #24)

- `main` reached this branch through `feat/9-ios-skeleton` (merge commits, no rebase). Conflicts in `crates/scanner-escl2/src/session.rs`, `src/fake.rs` and `Cargo.lock`: #23 (USB) and #14 (Wi-Fi) had each handled `#nrdBUSY`.
- **One BUSY handling in `scanner-escl2`:**
  - Every command's data block is read before BUSY is checked (`command_once`), which also closes #23's F2 caveat (BUSY returned before draining an announced data block).
  - `STAT` answered BUSY is not retried in `command`: `feeder_state` reports `FeederState::Busy` (#14). `wait_for_paper` waits through it, an Empty feeder resets the count, and after `BUSY_TIMEOUT` (15 s) of continuous BUSY it returns `SessionError::Busy` (#23 F2).
  - Every other command answered BUSY is sent again up to `BusyRetry` (10 × 500 ms) before `SessionError::Busy` (#14). This changes #23's "BUSY on any other command stays fatal": `scan-cli` over USB now also retries INFO/CAPA/PARA/TRDT/FIN for about 5 s. No test pinned the old behaviour.
  - `Scanner` holds `Option<T>`; `Drop` sends FIN best-effort when not cleanly closed (#23 F1). That FIN goes through `BusyRetry`, so a drop can block up to about 5 s on a busy scanner; in the bridge's reconnect path the old session's drop sends FIN over the broken connection first (fails at once on a real broken pipe).
- **Not unified (operator's call):** `scanner-ffi`'s `ScanSession::wait_for_paper` keeps its own cancellable loop and waits through `Busy` with no 15 s bound, as #14 designed; it does not use `Scanner::wait_for_paper`. Whether the app should get the bound too is open.
- ~~**Fake:** two STAT-busy knobs stay — `with_busy_polls(n)` (#23, before the empty polls, reply `#nrdBUSY`) and `with_busy("STAT", n)` (#14, after the empty polls). Merging the two busy knobs is a cleanup candidate.~~ — superseded 2026-12-12 (`66dec1e`): one knob, `with_busy("STAT", n)`; see § Review fixes notes. Still current: `with_status_in_data()` (#23) answers STAT in the ES-50 shape (tokens only in the data block); the default stays the recorded DS-80W shape.
- **Tests covering it** (all kept from both sides, all green): `session.rs` unit tests `wait_for_paper_retries_through_a_transient_busy`, `wait_for_paper_gives_up_after_a_persistent_busy`, `a_dropped_scanner_sends_a_finish`, `a_closed_scanner_sends_exactly_one_finish`; `tests/scan.rs` `a_scan_the_scanner_is_briefly_busy_for_is_sent_again`, `a_scanner_that_stays_busy_is_reported_busy`, `waits_for_paper_when_the_status_comes_in_the_data_block` and the STAT-busy wait test; `tests/ds80w_wifi.rs` `the_real_busy_status_while_paper_is_pulled_in_means_ask_again`, `the_real_busy_status_reads_as_busy_not_as_a_problem`; `tests/usb.rs`; `tests/network.rs`; `scanner-ffi/tests/session.rs` `a_scanner_busy_pulling_in_the_paper_is_asked_again`.
- **`Cargo.lock`** regenerated by cargo from main's lock (all of main's versions kept), the bridge's versions pinned back with `cargo update --precise`; only `serde`/`serde_core`/`serde_derive` moved 1.0.229 → 1.0.230 because 1.0.229 is yanked.
- Verified locally: `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace` — green. iOS is built by CI.

## CI (2026-12-06)

- `4817483`: Rust run 47627974533 success (fmt, clippy -D warnings, `cargo test --workspace`); iOS run 47627974532 success — bridge built (both slices, bindings), build-for-testing, light tests, dark walk. All 10 `NetworkScannerTests` in the result bundle. Screenshots (`ios-screenshots`): Nastavení shows Skener (status + Adresa 192.168.223.1) and Diagnostika skeneru ("Zatím žádné skenování" + hint); Skenování shows "Skener čeká na papír" and the DIRECT-… Wi-Fi note. Sample services, so the share button and problem messages are not in the screenshots.

## Implementation notes (implementer, 2026-12-06)

- **Bridge API** (`crates/scanner-ffi`, UniFFI 0.33 proc-macros): `ScanSession(address)` does no I/O; `open()` connects (5 s), locks, reads capabilities and checks the scan parameters; `waitForPaper()` polls STAT every 500 ms and checks a cancel flag between polls; `scan()` returns the receipt cut to the paper (`crop_to_paper`) as a gray JPEG (quality 85) with width, height, dpi (300); `finish()` sends FIN and releases (idempotent); `recording()` is the session's `RecordingTransport` text with every image data read replaced by `(N image bytes left out)`. `scannerIsReachable(address, ms)` opens and closes a TCP connection only (2 s from the app). Reply timeout 30 s. Typed `ScannerProblem` kinds; the technical cause stays in `detail` for the recording.
- **Why the constructor does no I/O:** a failure during lock or capabilities still leaves a recording to share (acceptance 4).
- **iOS:** `ScannerBridge` framework target compiles the generated Swift (Swift 5 mode) and links `ScannerFFI.xcframework`; `SWIFT_INCLUDE_PATHS` points at `ScannerBridge/Generated/include` (header + `module.modulemap`). The app sees the bridge only in `Services/Scanner/BridgeScannerLink.swift`, behind `ScannerLink`; `NetworkScanner` (the real `ScannerService`) is unit-tested against `FakeScannerLink`.
- **Diagnostics file:** `Caches/ScannerDiagnostics/scanner-diagnostics.txt`, every session (scanned, cancelled, problem) newest first with a header (times, app version, address, model, outcome + technical cause), capped at about 2 MB, shared from Nastavení → Diagnostika skeneru.
- ~~**Retry on the Scan screen:** after a problem it asks the scanner again every 2 s; a connection problem's message clears once the scanner waits for paper, a paper problem's message stays until the scan starts.~~ — superseded 2026-12-06 (UAT finding): the automatic retry looped on the phone; a problem now stops the scan and shows Zkusit znovu (`9ed3ef5`).

## Review fixes notes (implementer, 2026-12-12)

- **S1** (`693ea08`): `Scanner::close` takes the transport whether FIN succeeded or not, so `Drop` never sends a second FIN. RED observed (`a_failed_close_sends_exactly_one_finish`: 2 FIN before, 1 after). `Drop` itself is unchanged (FIN through `BusyRetry`); the reviewer's suggestion to make the drop FIN a single attempt was not taken, it is not in the approved scope.
- **S2** (`bfcc7fe`): new `Scanner::abandon` gives a session up without FIN; the bridge's reconnect path abandons the lost session instead of dropping it. RED observed with a fake whose reads block 2 s and time out (`TimedOutConnection` in `scanner-ffi/tests/session.rs`): FIN went to the dead connection before. Cancel is checked in the reconnect pauses, so it returns within one poll there. Not interrupted: a `connect_scanner` already in progress (TCP connect up to 5 s, then lock/INFO/CAPA replies up to 30 s each) — that would mean closing the socket from another thread, a design choice left to analysis. BUSY while waiting still waits until the user cancels (unchanged, no bound). On the real transport, dropping the abandoned `NetworkTransport` only writes the 12-byte UNLOCK frame and reads nothing, so it does not wait for a reply either. The write timeout is 30 s, but a write that small goes into the socket buffer.
- **S3** (`66dec1e`): `FakeScanner::with_busy_data` makes every BUSY reply carry a data block, and the fake now refuses a request while announced data is unread (as the wire would). Tests: `a_busy_status_carrying_data_is_drained_and_the_wait_goes_on`, `a_busy_reply_carrying_data_is_drained_before_it_is_sent_again`. They pass on the current `command_once` (drain before BUSY, from `3f54da3`) and were checked to fail with BUSY checked before the drain. Since data-block tokens join the reply's tokens, a BUSY token in the data block (#28's mirror case) is also read as BUSY. **`BusyRetry` covers every command but STAT: INFO, CAPA, PARA, TRDT, IMG, CAN and FIN**, over Wi-Fi and USB (refs #28; the USB behaviour change from #23's "BUSY on any other command stays fatal" is pinned by `a_scan_the_scanner_is_briefly_busy_for_is_sent_again` and `a_scanner_that_stays_busy_is_reported_busy`, which run on the transport-independent fake). Whether #28 closes is the operator's call.
- **One STAT-busy knob** (`66dec1e`): `with_busy_polls` removed; its two tests use `with_busy("STAT", n)`, which with no empty polls answers BUSY from the first poll, as before.
- **S4** (`29b7486`): new `ScannerProblem::StillBusy` (from `SessionError::Busy`, BUSY after every retry or the 15 s STAT bound) → Swift `ScanProblem.stillBusy` → `scan.problem.stillBusy`: "Skener je teď zaneprázdněný. Chvíli počkej a klepni na Zkusit znovu." / "The scanner is busy right now. Wait a moment and tap Try again." `Busy` (lock refused, frame refused) keeps "another device". scan-cli: "Skener je teď zaneprázdněný. Počkejte chvíli a spusťte příkaz znovu."
- **Sample services in unit tests** (`6e53b47`): `ServiceChoice` in `App/DatoReceiptApp.swift` picks the sample services for `--sample-services` or when XCTest hosts the app (`XCTestConfigurationFilePath` in the environment); `testTheUnitTestHostRunsOnTheSampleServicesSoNoTestTouchesTheNetwork` asserts it in the running host (acceptance 15).
- **One `scanner_address`** (`44ed1b3`): in `scanner_escl2::network` (beside `DEFAULT_PORT`), the trimming version; the bridge and scan-cli re-export it, all earlier tests kept.
- Swift RED is CI-only, as before (no Xcode run in this session).
- Verified locally: `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace` 148 passed (the two reachability tests rerun outside the sandbox, which blocks local listeners).

## Round-2 fixes notes (implementer, 2026-12-12)

- **S7b** (`d214f5b`): `Drop` sends FIN through `command_once`, one attempt without `BusyRetry`. RED observed: `a_dropped_scanner_tries_its_finish_once_even_when_busy` counted 4 FINs (1 + 3 retries) before the change and 1 after. `close` keeps `BusyRetry` and the existing drop tests stay green.
- **S7c** (`e40e0d4`): `abandon_if_lost` in the bridge gives up the session when `scan()` or the end of `wait_for_paper` (after the last reconnect) reports `ConnectionLost`, so `finish()` sends no FIN to a dead connection. RED observed: `a_connection_lost_during_the_scan_gets_no_finish` and `a_connection_lost_after_the_last_reconnect_gets_no_finish` each counted 1 FIN before the change and 0 after. `TimedOutConnection` gained a `dead_read` field: the earlier tests keep 2 s and the new ones use 20 ms.
- ~~**S7a**: stopped, see Questions.~~ — answered (B) 2026-12-12, done in `067b6a5`:
  - **Seam.** `Connect` makes one connection and returns a `Connection { interrupt, greeting }`. `Connection::ready(transport)` wraps a fake. The session's source is now a queue of connectors (`ScanSession::over_connectors`). `over`/`over_connections` wrap their transports, so every earlier test is unchanged.
  - **Phase 1.** `connection()` runs the connect on a `scanner-connect` helper thread and waits on a channel, checking the cancel flag every poll interval. On cancel it returns `Cancelled`, and the helper thread ends on its own within the 5 s connect timeout, dropping its socket. No new dependency.
  - **Phase 2.** The connection's interrupt is armed only while `greet` runs: the welcome and frame lock (`NetworkTransport::open`), the ESC/I-2 lock, INFO, CAPA and the parameter check. `cancel` calls it. For the network it is `shutdown(Both)` on a `try_clone` of the stream. A cancel that arrives before the arming cuts at once. After a greeting fails, a cancelled session reports `Cancelled`.
  - **Not armed afterwards.** A cancel while waiting for paper still ends between polls and `finish` still sends FIN over the live connection. `cancelling_an_open_session_leaves_its_connection_for_the_finish` checks this.
  - **Tests**, all in `scanner-ffi/tests/session.rs`. RED was first a compile failure: the seam did not exist.
    - `cancelling_while_the_scanner_is_being_connected_returns_at_once`: the connect hangs 5 s; cancel returns in under 1 s.
    - `cancelling_while_the_scanner_is_locked_and_asked_returns_at_once`: a silent fake whose reads block until its socket is cut. It checks that cancel cut it.
    - `cancelling_while_a_silent_scanner_is_greeted_shuts_the_socket_down`: a real localhost listener that never sends the welcome. With the shutdown disabled it failed after 10 s; with it, it passes. It binds a port, so in the sandbox it fails like the two reachability tests; outside the sandbox it passes.
  - **Swift** needs no change: `NetworkScanner` already treats `Cancelled` from `open` as a cancelled scan.
- CI on `30572de` (S7a): Rust run 49001800092 success (https://github.com/zajdasoft/dato-receipt/actions/runs/49001800092; the port-binding tests run there unsandboxed); iOS run 49001800031 success (https://github.com/zajdasoft/dato-receipt/actions/runs/49001800031).
- Verified locally on `067b6a5`: fmt, clippy -D warnings, `cargo test --workspace` 155 passed (the three tests that bind a port were rerun outside the sandbox).
- Verified locally on `7b2ae05`: fmt, clippy -D warnings, `cargo test --workspace` 151 passed. The two reachability tests were rerun outside the sandbox.

## Notes back to analysis

- **First hardware contact.** Neither `scanner-escl2` nor the bridge has met a real DS-80W yet; the diagnostics file is the instrument for the demo. Hypotheses to check first if a scan fails: the double lock (frame-level `LOCK` in `NetworkTransport::open` and ESC/I-2 `1C 58` in `Scanner::open`, both from #2), the reachability probe (TCP connect then immediate close, every 5 s on the list and in Nastavení; skipped while a scan session is open) disturbing the scanner, and the 30 s reply timeout on a long receipt.
- ~~**Unit-test host probes the network.** The unit tests run hosted in the live app, whose list screen probes `192.168.223.1` every 5 s from the simulator (fails quietly). The tests themselves use fakes only; worth a launch argument later.~~ — resolved 2026-12-12 (`6e53b47`).
- ~~**`scanner_address` is duplicated** in `crates/scanner-ffi/src/address.rs` and `apps/scan-cli/src/lib.rs`; candidate to move into `scanner-escl2::network` (separate ticket).~~ — resolved 2026-12-12 (`44ed1b3`).
- ~~**`ScannerConnection.notYetSupported`** stays (Done/Detail branch on it) but no live scanner sets it now; candidate for removal.~~ — resolved 2026-12-12 (`28234d9`).
- **Recording format:** image reads are replaced by `< (N image bytes left out)`, which `parse_recording` cannot replay; fine for diagnostics, a replay fixture would need the image bytes substituted instead.
- **Checkpoint skipped** after the failing integration tests (see Questions) because of the time box.

## Review

(reviewer appends a dated entry per run)

## UAT

- **Finding (2026-12-06), first hardware test, build 0.2.0 (9), operator's iPhone on DIRECT-… Wi-Fi.** Connects, locks, reads INFO and CAPA, then every session ends `unreadable – reply is 0 bytes, shorter than a block header`; the app starts a new session every 2–3 s and the Scan screen flickers. Shared diagnostics: 12 identical sessions. Verified against the bytes and the code (implementer, 2026-12-06):
  1. **Feeder state in the STAT data block — confirmed.** Reply block `STATx000000C#nrdNONE#---`, 12 data bytes `#ERRADF PE  `. `feeder_state` read only reply-block tokens, so an empty feeder read as Ready and the session went to PARA. The fake DS-80W put `#ERR` in the reply block, which is why the tests passed. Fix: `Scanner::command` adds the tokens of every non-image data block to the reply (`2b8585d`); the fake now answers STAT (and PARA) as recorded. Starting the scan now follows the ADF's own STAT: no `ERR` in reply or data block.
  2. **PARA reply one read late — confirmed, root cause in the network transport.** The scanner answers every passthrough frame; the request block `PARAx0000064` sent with reply length 0 gets an empty frame back. `NetworkTransport::exchange` did not read a frame for reply length 0, so the parameters' read got that empty frame (0 bytes) and FIN's read got `PARAx0000000#nrdNONE#parOK  #---`. SANE's epsonds network read also reads the frame header back when no data is expected, and sends header and parameters as two passthrough frames like we do (behaviour only, R9). Fix: always read the answer frame (`2b8585d`).
  3. **Retry loop — fixed in the app.** A problem stops the scan; the message shows with Zkusit znovu, which starts the next attempt. The connection check never overlaps a session: a scan waits for a check in flight, and no check starts during a session (`9ed3ef5`).
  - Regression tests: `crates/scanner-escl2/tests/ds80w_wifi.rs` replays the real exchange (`tests/fixtures/ds80w-wifi-2026-12-06.rec`: lock, INFO, CAPA, STAT; serial number zeroed, no image data) through `ScriptedTransport` (feeder reads Empty) and over `NetworkTransport` with the real frames plus the empty answer and the real PARA reply (the scan reaches IMG). Both fail on the previous code. `tests/network.rs` gains the empty-answer case; Swift tests cover stop-and-retry and probe/session ordering.
  - Not yet seen on hardware: a STAT with paper in, and the IMG transfer. The next build's diagnostics will show them.
  - CI on `480b101`: Rust run 47634043969 success (fmt, clippy, workspace tests); iOS run 47634043975 success (bridge, build, light tests, dark walk), the new stop-and-retry and probe-ordering tests among them. Ready for a TestFlight build.
- **Finding 2026-12-06 #2, build 0.2.0 (10), operator's iPhone.** The scan **works end to end** on the real DS-80W (session 10:39:00Z, outcome scanned: PARA ok, TRDT, IMG polled with empty `IMG x0000000#---` replies until data, 5 image blocks of up to 262144 bytes, `#peni0002550i0002772`, FIN). Two problems remained (from the coordinator's excerpt of the operator's diagnostics; the full file was not passed to the implementer, the tests use the quoted bytes):
  1. **`#nrdBUSY` while the paper is pulled in ended the session as Busy (10:38:50Z).** Waiting polled STAT (`#ERRADF PE  ` in the data block); at insertion STAT answered `STATx0000000#nrdBUSY#---` and the session ended Busy + FIN. Fix (`efa0c85`): `FeederState::Busy`, waiting asks again, the scan starts only when STAT shows neither ERR nor BUSY; any other command answered BUSY is sent again up to 10 × 500 ms (`BusyRetry`) before Busy is reported. Evidence: SANE epsonds retries INFO and FIN on BUSY (behaviour only, R9). How the DS-80W answers PARA/TRDT right after loading is not in the recordings seen; the retry covers it if it answers BUSY.
  2. **Connection lost after ~2 min of waiting (10:36:31Z–10:38:26Z, ~25 empty STAT polls, `Broken pipe (os error 32)`).** Whether the scanner dropped the session or iOS suspended the socket cannot be told from the bytes. Fix (`efa0c85`): while waiting for paper the bridge reopens the connection (connect, lock, INFO, CAPA) up to 4 times after 1, 2, 4, 8 s (time for the scanner to drop the broken session's lock), writing `# connection lost (…); reconnecting, attempt n of 4` into the recording, then reports connectionLost. Lock released between polls: rejected for lack of evidence — SANE locks once per session and never polls; revisit if the recording shows reconnects failing with Busy.
  - Also (`d8c3599`): a scan waits 1 s after a reachability check before connecting (SANE waits 1 s after probing a network scanner).
  - Regression tests: `crates/scanner-escl2/tests/ds80w_wifi.rs` (the recorded BUSY STAT block after the real empty one: waiting asks again; feeder state Busy), `tests/scan.rs` (PARA/TRDT busy retried; INFO busy beyond the retries is Busy), `crates/scanner-ffi/tests/session.rs` (a connection breaking with the phone's error after three empty polls is reopened and the scan completes; give-up after 4 attempts; BUSY while loading), Swift settle-time test.


## Review (2026-12-12)

Reviewer, against the base `feat/9-ios-skeleton` at `494cca4`. Head is `34c1ab4`. The merge resolution in `3f54da3` got special attention. Feature freeze applies: this review fixes nothing and does not un-draft the PR.

**Gate**
- Status is `completed`. The Scope matches the issue body. The Tasks are ticked with hashes that exist on the branch.
- The four UAT fix commits (`2b8585d`, `9ed3ef5`, `efa0c85`, `d8c3599`) are recorded in the UAT findings and the Commit log, not under Tasks. They sit within acceptance 2.
- The Commit log has no hash for `e7b2f75` ("this commit") or for the merge `3f54da3`, and it leaves out the merge `34c1ab4`.

**Tests and lint**
- B1 passed. `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -- -D warnings` are green.
- `cargo test --workspace`: 139 passed, 0 failed. The two `scanner-ffi` reachability tests need a local listener. The reviewer's sandbox blocks that, so they were rerun outside it and are green.
- CI on `34c1ab4` is green: Rust run 48972633128 and iOS run 48972633130 (bridge, simulator build, tests).
- The full suite ran because the diff touches `Cargo.toml` and `Cargo.lock`, which are FOUNDATIONAL_PATHS.

**Rule walk**
- B2: passed, apart from the Commit log nit above.
- B3: passed. There are no secrets. `testflight.yml` reads only `secrets.*`.
- B4: passed. There is one branch and one PR (#15) for #14, and nothing was committed to `main`.
- R1: passed. Scan output goes to Je čitelná? and the existing flow, and no new text says the paper can go.
  - The operator has deferred the existing "Papír můžeš vyhodit" message to a later ticket, so it is not flagged here.
  - Nothing claims that the software guarantees the data.
- R2: passed. `NetworkScanner.savePage` writes `.atomic` (`NetworkScanner.swift:152`), the same as `DocumentCamera.swift:55`. The page is pre-confirmation capture, not lifecycle state.
- R3: not triggered. `receipt-core` is untouched.
- R4: passed for code. The scanner sits behind `ScannerLink`/`ScannerService`, and the Rust tests use `FakeScanner` and scripted transports.
  - The reachability tests bind a localhost listener only.
  - Finding S6 covers the unit-test host that probes `192.168.223.1`.
- R5: passed. There is no `unwrap`/`expect` outside tests and no made-up abbreviations. fmt and clippy are green.
- R6: passed. All new cs/en strings are kind and specific, say what to do, and never say "error"/"chyba". Finding S4 covers one message that gives wrong advice.
- R7: finding S5.
- R8: not triggered.
- R9: passed. The `scanner-escl2` changes are written from the recorded DS-80W bytes, with SANE cited for behaviour only.
  - BusyRetry (10 × 500 ms) and BUSY_TIMEOUT are timings, not scanner limits.
  - Scan limits still come from capabilities (`scan_parameters`).
- Supply chain (`Cargo.lock`): about 630 lines from UniFFI 0.33 and its tree (bridge only), and `jpeg-encoder`.
  - `serde`/`serde_core`/`serde_derive` move 1.0.229 → 1.0.230 because 1.0.229 is yanked.
  - main's versions are otherwise kept.

**Merge resolution `3f54da3` (BUSY unified)**
- Correct against both sides' tests:
  - #14's `BusyRetry` and `FeederState::Busy`.
  - #23's 15 s `BUSY_TIMEOUT` in `Scanner::wait_for_paper`, with Empty resetting the count.
  - #23's `Option<T>` + `Drop` FIN.
  - `with_status_in_data` and data-block tokens, now in `command_once`, so `request_tokens`/`feeder_state` do not extend twice.
  - Every listed test from both sides is present and green.
- STAT BUSY maps to `FeederState::Busy` without retry. Other commands are retried. A BUSY reply's data block is now drained before the BUSY check.

**Blockers**
- None.

**Should fix**
- S1: a failed `close` sends FIN twice, each time through BusyRetry.
  - `crates/scanner-escl2/src/session.rs:270-273`: when `close()` fails, `?` returns with `transport` still `Some`. `Drop` (`:340-346`) then sends FIN again with a second full BusyRetry.
  - On a scanner that stays busy that is about 5 s + 5 s. On a silent connection it is 30 s reply timeout + 30 s.
  - `NetworkScanner.swift:81/86/93/97/101` awaits `finish()` before showing the outcome, so the user waits that long after a timeout. Before the merge it was one 30 s FIN.
  - The shape came from main (#23 F1), and the merge multiplied the cost. `a_closed_scanner_sends_exactly_one_finish` covers only the success path.
  - Suggestion: `close` should take the transport before sending FIN, and FIN on `Drop` should be a single attempt (`command_once`).
  - Cite: B1 (no test for the failure path), PROJECT_NOTES "kind, specific" (`docs/workflow.md`).
- S2: the reconnect path now sends FIN on drop.
  - `crates/scanner-ffi/src/session.rs:220`: `*open = None` drops the old `Scanner`. Since the merge that sends FIN through BusyRetry.
  - On a broken pipe it fails at once, as the handoff says. On a `TimedOut` connection loss the FIN write can succeed and the read then blocks up to `REPLY_TIMEOUT` (30 s) before the reconnect.
  - `cancel` cannot interrupt that, because the flag is only checked in the loop.
  - Cite: R4/B1 (no fake covers a timed-out loss). The handoff states only the broken-pipe case.
- S3: the claim that #28 is closed has no test, and the USB behaviour change is unpinned.
  - `command_once` (`session.rs:308-337`) drains the data block before checking BUSY. That is open issue #28, but every BUSY reply in the fakes and fixtures announces 0 data bytes, so no test proves it.
  - BusyRetry also covers IMG and CAN, not only the INFO/CAPA/PARA/TRDT/FIN the handoff lists.
  - The `scan-cli`/USB path now retries for about 5 s, while `feat-23-usb-transport.md` still says "BUSY on any other command stays fatal", and no test pins the new behaviour.
  - Needed: a fake BUSY reply that carries data, plus a test or ticket for the USB retry. Link or close #28 when this merges (operator).
  - Cite: B1 (missing coverage, not tied to #14's acceptance criteria, so not a blocker).
- S4: BUSY after exhausted retries gives wrong advice.
  - `SessionError::Busy` → `ScannerProblem::Busy` (`crates/scanner-ffi/src/problem.rs:43`) → `scan.problem.busy`, "Skener teď používá jiné zařízení…" (`ScanProblem+Message.swift:11`). `scan-cli` `lib.rs:348` says the same.
  - Since `efa0c85`/the merge, that outcome also means "the scanner itself stayed busy" (for example PARA/TRDT right after loading), so the advice is wrong.
  - Cite: R6, PROJECT_NOTES "kind, specific".
- S5: the PR body has What/Why only and shows no result.
  - The handoff has the evidence: UAT finding #2 (session 10:39:00Z, scanned end to end) and the CI `ios-screenshots` artifact. Add an excerpt and a screenshot to the PR body.
  - Precedent: `feat-2` review. Cite: R7.
- S6: recognized debt without tickets. None of these is in the open issues:
  - The unit-test host probes `192.168.223.1` every 5 s (R4; launch argument).
  - `scanner_address` is duplicated in `scanner-ffi/src/address.rs` and `scan-cli`.
  - `ScannerConnection.notYetSupported` is dead.
  - The fake's two STAT-busy knobs need merging.
  - Each needs a ticket (debt rule).

**For the operator (flagged, not decided)**
- The bridge's own wait is unbounded on BUSY.
  - `crates/scanner-ffi/src/session.rs:212-215`: `FeederState::Busy` pauses and loops with no 15 s bound, and it also resets `reconnects`.
  - A scanner wedged busy (cf. #26) keeps the Scan screen on "waiting" until the user cancels.
  - Whether the app takes the 15 s bound is a product decision. A ticket is needed either way.

**Nits**
- B2: the Commit log lacks hashes for `e7b2f75`/`3f54da3` and omits `34c1ab4`. The Tasks list does not reference the UAT fix commits.

**Verdict: clean pass.** There are no blockers and no open security finding. The label moves to `status:ready-for-uat`. The PR stays a draft on the operator's instruction (feature freeze), and the operator decides after UAT. The should-fix items are real and need fixes or tickets before or after merge, at the operator's call.

## Review (2026-12-12, round 2)

The reviewer checked head `7a3911d` against the base `feat/9-ios-skeleton`.
- The delta `1b040dc..7a3911d` (the review fixes S1–S4 and the debt items) was read line by line. The whole PR was walked again.
- Feature freeze applies: this review fixes nothing and does not un-draft the PR.
- Items the design session accepted were checked for correctness only:
  - the four deleted Swift tests,
  - `SessionError::Busy` → `StillBusy`,
  - waiting through BUSY until cancel,
  - the FIN/connect observations,
  - paper and LLM out of scope.

**Gate**
- Status is `completed`. Every "Review fixes" task is ticked with hashes that exist on the branch.
- Each delta commit maps to a task:
  - `693ea08` S1
  - `bfcc7fe` S2
  - `66dec1e` S3 and the single knob
  - `29b7486` S4
  - `44ed1b3` the shared address
  - `6e53b47` the sample host
  - `28234d9` notYetSupported
  - `7ae2762`, `0197f31` and `7a3911d` are the handoff.
- The added scope and acceptance criteria 11–15 in issue #14 match the handoff's tasks. The round-1 Commit log nit is fixed (`e7b2f75`, `3f54da3`, `34c1ab4` are listed).
- No file in the delta is outside the added scope. The `apps/ios/README.md` change in `28234d9` documents the removal and the sample host.

**Tests and lint**
- B1 passed.
  - `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -- -D warnings` are green.
  - `cargo test --workspace`: 148 passed, 0 failed. The two `scanner-ffi` reachability tests bind a local listener, which the sandbox blocks, so they were rerun outside it and are green.
- The full suite ran because the PR touches `Cargo.toml` and `Cargo.lock`, which are FOUNDATIONAL_PATHS.
- CI on `7a3911d` is green: Rust run 48998649613 and iOS run 48998649636. CI on `0197f31` is also green: 48997062932 and 48997062921.
- Acceptance 11–15, one by one:
  - 11: `a_failed_close_sends_exactly_one_finish`.
  - 12: `a_reconnect_after_a_timeout_does_not_wait_for_a_finish_to_the_dead_connection` and `cancelling_while_reconnecting_after_a_timeout_returns_at_once` use the `TimedOutConnection` fake with a 2 s dead read.
  - 13: `a_busy_status_carrying_data_is_drained_and_the_wait_goes_on` and `a_busy_reply_carrying_data_is_drained_before_it_is_sent_again`. The fake now refuses a request while announced data is unread, so these tests would catch a missed drain.
  - 14: `a_scanner_that_stays_busy_is_told_apart_from_one_in_use_elsewhere` (Rust), `a_scanner_that_stays_busy_is_not_blamed_on_another_device` (scan-cli) and `testAScannerThatStaysBusySaysSoAndDoesNotBlameAnotherDevice` (Swift, cs/en).
  - 15: `ServiceChoice` plus `testTheUnitTestHostRunsOnTheSampleServicesSoNoTestTouchesTheNetwork`. A grep of `DatoReceiptTests` found no `BridgeScannerLink`, no `AppServices.live` and no real link. `NetworkScannerTests` run on `FakeScannerLink`.

**Correctness of the fixes**
- S1:
  - `Scanner::close` (`crates/scanner-escl2/src/session.rs:272-276`) takes the transport whatever FIN returns, so `Drop` cannot send FIN a second time.
  - The success path is unchanged.
- S2:
  - `Scanner::abandon` (`session.rs:280-282`) clears the transport, so `Drop` sends no FIN.
  - The reconnect path (`crates/scanner-ffi/src/session.rs:221-223`) abandons the lost session before the pause.
  - Cancel is checked in `pause_for` and again before `connect_scanner`.
- S3:
  - `with_busy_data` covers STAT, PARA and every other command.
  - `with_busy_polls` is removed. Its two tests still test the same thing with `with_busy("STAT", n)`, because the busy answer comes only after the empty polls and both tests have none.
- S4:
  - `ScannerProblem::StillBusy` (`problem.rs:16-18`, mapped at `:47`) goes to `BridgeScannerLink.swift:77`, then `ScanProblem.stillBusy`, then `scan.problem.stillBusy`.
  - `LockRefused` and `Refused` still give "another device".
  - The scan-cli `lib.rs:337-339` arm is split the same way.
- Shared address: `scanner_escl2::network::scanner_address` is the trimming version. The bridge and scan-cli re-export it, and a test covers trim, port, IPv6 and host name.
- `notYetSupported` removal:
  - No reference is left in `apps/`, `crates/` or `docs/ui`.
  - The four removed strings are gone. `photo.failed` and `review.retakePhoto` stay, because the list and Review still use them.
  - Vyfotit stays on the list.

**Rule walk**
- B2: passed (see Gate). Nits are below.
- B3: passed. There are no secrets in the delta.
- B4: passed. There is one branch and one PR (#15) for #14, and nothing was committed to `main`.
- R1: passed.
  - Done still offers the bin only once the receipt is stored remotely, and that code is untouched.
  - The photo fallback that was removed could not be reached.
  - No new text says the paper can go or that the software vouches for the data.
- R2: not triggered. No receipt or lifecycle write changed.
- R3: not triggered. `receipt-core` is untouched.
- R4: passed.
  - The new behaviour runs against fakes: `FailingFinish`, `TimedOutConnection`, `FakeScanner::with_busy_data`.
  - The unit-test host no longer probes `192.168.223.1`, which resolves round-1 S6(a).
- R5: passed.
  - There is no `unwrap`/`expect` outside tests in the delta, and there are no abbreviations.
  - fmt and clippy are green.
- R6: passed.
  - `scan.problem.stillBusy` is Czech (informal, like the app) and English. It is kind and says what to do ("Chvíli počkej a klepni na Zkusit znovu"), the button is really labelled Zkusit znovu / Try again, and it does not say "chyba".
  - scan-cli uses the formal tone, like its other messages.
- R7: passed. The PR body's Results section shows the DS-80W end-to-end session, the CI screenshots run and the review fixes. One stale sentence is a nit.
- R8: not triggered.
- R9: passed. These are fake and test changes plus `close`/`abandon`. No SANE code is involved and no scanner limit is hard-coded.
- Debt: round-1 S6 is resolved:
  - (a) is fixed by `6e53b47`.
  - (b) is fixed by `44ed1b3`.
  - (c) is fixed by `28234d9`.
  - (d) is fixed by `66dec1e`.
- Round 1's operator item (the bridge waits through BUSY with no bound) was settled by the design session: it keeps waiting until cancel, and no ticket is needed.

**Blockers**
- None.

**Should fix**
- S7, ticket needed (debt rule). None of the open issues covers the observations the design session accepted:
  - (a) Cancel cannot interrupt a `connect_scanner` already in progress (`crates/scanner-ffi/src/session.rs:231`; TCP connect takes up to 5 s, then lock/INFO/CAPA up to 30 s each).
  - (b) FIN on `Drop` still goes through `BusyRetry` (`crates/scanner-escl2/src/session.rs:349-355`), so it takes up to about 5 s on a busy scanner.
  - (c) One related path the accepted list does not name: a connection lost during `scan()`, or lost after the last reconnect (`crates/scanner-ffi/src/session.rs:218` guard fails, `:236` returns with the session still in `open`), leaves the dead scanner in `open`.
    - `finish()` (`session.rs:260-263`) then sends FIN to it through `close()`.
    - On a timed-out connection that is up to the 30 s reply timeout, and `NetworkScanner` awaits `finish()` before it shows the problem.
    - S1 makes it one FIN instead of two.
    - This predates S2 and is outside S2's approved wording ("reconnect"), so it is not a blocker.
  - Cite: debt rule; B1 (no fake covers (c)).
- #28 is now pinned by tests on the transport-independent fake. Linking or closing it when this merges is the operator's call.

**Nits**
- B2: the Commit log lists `7a3911d` as "(this commit)" with no hash, the same pattern as round 1.
- B2: a stale duplicate in the handoff. At § "2026-12-12 — main merged in", the **Fake** bullet (line 108) strikes through only its heading. The old paragraph follows unstruck and still says the two knobs stay, `with_busy_polls` included. The three resolved items in § Notes back to analysis (lines 140–142) have the same problem, so they read as current.
- R7: the PR body's `## What changed` has two stale sentences:
  - "FIN is sent on drop" does not mention `abandon`.
  - "The bridge's own wait has no BUSY bound yet; that is the operator's call" has since been decided.
- R6 / #25: the new Czech scan-cli message (`apps/scan-cli/src/lib.rs:338`) follows R6 as written and the approved S4. It adds one line to #25's sweep, so note it there. It is not a defect.

**Verdict: clean pass.** There are no blockers and no open security finding.
- The label stays `status:ready-for-uat`; the transition is a no-op.
- The PR body is left as it is, because its `## What changed` came from round 1.
- The PR stays a draft on the operator's instruction (feature freeze).
- The should-fix items need tickets, at the operator's call.

## Review (2026-12-12, round 3)

The reviewer checked head `b4d4133` against the base `feat/9-ios-skeleton`.
- The delta `8a43ab2..b4d4133` was read line by line: S7b `d214f5b`, S7c `e40e0d4`, S7a `067b6a5`, plus the handoff commits. The whole PR was walked again.
- Feature freeze applies: this review fixes nothing and does not un-draft the PR.

**Gate**
- Status is `completed`. Every task under § Round-2 findings is ticked, and its hash is on the branch:
  - S7a `067b6a5`
  - S7b `d214f5b`
  - S7c `e40e0d4`
  - nits and CI in `7b2ae05`, `8b07708`, `30572de`, `b4d4133`
- Every delta commit maps to a task. No file in the delta is outside the tasks' files:
  - `crates/scanner-escl2/src/session.rs`
  - `crates/scanner-ffi/src/{lib,session}.rs`
  - `crates/scanner-ffi/tests/session.rs`
  - the handoff
- Drift: issue #14's body and comments stop at the 2026-12-12 added scope (acceptance 11–15). S7a/b/c are not in the issue. See Should fix S8.
- S7a's Question is answered (B), and the build matches the answer: a helper-thread connect, `shutdown(Both)` on a `try_clone`, and no new dependency (`Cargo.toml` and `Cargo.lock` are untouched in the delta).

**Tests and lint**
- B1 passed.
  - `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -- -D warnings` are green.
  - `cargo test --workspace`: 155 passed, 0 failed.
    - The three tests that bind a local port failed in the sandbox (EPERM): the two reachability tests and `cancelling_while_a_silent_scanner_is_greeted_shuts_the_socket_down`.
    - They were rerun outside it. `scanner-ffi --test session` ran 3 times in a row, 19/19 each run, with no flake.
- CI: `30572de` (the S7a code) is green, Rust run 49001800092 and iOS run 49001800031. `b4d4133` changes only the handoff, so Rust is green there and the iOS gate correctly skips.
- The full PR touches FOUNDATIONAL_PATHS (`Cargo.toml`, `Cargo.lock`), so the full suite ran.

**Correctness of the delta**
- **S7b** (`scanner-escl2/src/session.rs:349-356`):
  - `Drop` sends FIN once through `command_once`, and `close` keeps `BusyRetry`.
  - The test `a_dropped_scanner_tries_its_finish_once_even_when_busy` is valid. RED was 4 FINs, GREEN is 1.
- **S7c** (`scanner-ffi/src/session.rs:320-323, 335-341, 418-426`):
  - `abandon_if_lost` takes the dead scanner out of `open` on `ConnectionLost`, both from `scan()` and after the last reconnect, so `finish()` sends no FIN to it.
  - Other problems still leave the session for `finish`.
  - Both tests are valid. RED was 1 FIN, GREEN is 0.
- **S7a, phase 1** (`session.rs:159-193`):
  - The connector is taken under the `source` lock, which is released before the spawn.
  - The wait polls the cancel flag every `poll_interval`: 500 ms in the app, 5 ms in tests.
  - A connection that finishes after the wait gave up goes to a dropped receiver. `send` fails, and the `Connection` drops with both fds (the stream and its clone), so nothing leaks.
  - The TCP connect sends nothing to the scanner. The welcome and lock are in `greeting`, which runs only on the session thread.
  - A failed spawn maps to `NotReachable`. `RecvTimeoutError::Disconnected` (a panicking connector) maps to `NotReachable`.
- **S7a, phase 2** (`session.rs:197-227, 362-367`):
  - The `arm`/`cancel` race is sound. `arm` holds the interrupt lock across the flag check and the store. `cancel` stores the flag (SeqCst) before it takes the lock. So either `arm` sees the flag and cuts at once, or `cancel` finds the armed interrupt. No interleaving loses the cut.
  - Neither path holds another lock while it calls the interrupt. `shutdown` does not block, so there is no deadlock with `open`, `source` or `interrupt`.
  - `Mutex<Option<Box<dyn Fn() + Send>>>` keeps `ScanSession` `Sync` for UniFFI.
  - The interrupt is cleared on every path after `greet`, which drops the clone's fd. While waiting for paper the interrupt is not armed, so FIN still goes over the live connection (test `cancelling_an_open_session_leaves_its_connection_for_the_finish`).
  - After `shutdown(Both)`, `NetworkTransport::read_frame`'s `read_exact` gets EOF and fails at once. `Err(_) if cancelled` maps to `Cancelled`.
- **Swift**: `NetworkScanner` already handles `Cancelled` from `open`, so no Swift change is needed. The FFI surface is unchanged (`Connect` and its companions are not `uniffi`-exported).

**Test validity (S7a)**
- `cancelling_while_the_scanner_is_being_connected_returns_at_once`: the connector blocks for 5 s, and the test asserts a return under 1 s. An inline connect would fail it.
- `cancelling_while_the_scanner_is_locked_and_asked_returns_at_once`: the first exchange is the ESC/I-2 lock inside `greet`, so this is phase 2. Without the interrupt it blocks for 5 s. The test also asserts `socket.is_cut()`.
- `cancelling_while_a_silent_scanner_is_greeted_shuts_the_socket_down`: a real loopback socket with a 30 s reply timeout. Without the shutdown the 10 s `recv_timeout` fails. The handoff reports that RED was observed. See Nits for what it does not assert.
- The loopback listener follows the reachability tests' precedent, and no real scanner or external network is reached (R4).

**Rule walk**
- B1: passed (above).
- B2: passed with S8 (issue drift) and a nit (the Commit log's "(this commit)").
- B3: passed. There are no secrets in the delta.
- B4: passed. There is one branch and one PR (#15) for #14, and nothing went to `main`.
- R1: not triggered. No lifecycle, journal or upload change.
- R2: not triggered. Nothing writes receipt data.
- R3: not triggered. `receipt-core` is untouched.
- R4: passed. The new seam (`Connect`/`Connection`) keeps the network behind closures. Tests use fakes (`SilentScanner`, `Socket`, `TimedOutConnection`) and loopback only.
- R5: passed.
  - No `unwrap`/`expect` outside tests in the delta.
  - Identifiers are full words (`connection`, `interrupt`, `greeting`, `connectors`).
  - fmt and clippy are green.
- R6: not triggered. No user-facing text changed.
- R7: passed with a nit. The PR body's `## What changed` covers S7b/S7c, but not that Zrušit now works while connecting.
- R8: not triggered.
- R9: passed. The `scanner-escl2` change is `Drop` → `command_once` plus a test. No SANE code, and no hard-coded limit.
- Debt: nothing new leans on known debt. Round-2 S7 is resolved in the branch, not ticketed.

**Blockers**
- None.

**Should fix**
- S8: issue #14 does not carry the round-2 scope.
  - The issue's "Change approved by the operator (2026-12-12)" lists only S1–S4 and the debt items, with acceptance 11–15.
  - S7a/b/c, the operator's "fixed here rather than ticketed", appear only in the handoff (§ Round-2 findings).
  - Add them to the issue as added scope and acceptance 16–18, so the contract matches the handoff.
  - Cite: B2 (gate: handoff and issue Scope drift).

**Nits**
- Doc accuracy, `crates/scanner-ffi/src/session.rs:156-158` and handoff § Round-2 fixes notes. The comment says "an abandoned attempt ends within its connect timeout".
  - `address::connect` (`crates/scanner-ffi/src/address.rs:9-22`) resolves without a timeout. It then tries each resolved address for 5 s.
  - For the default IP literal the attempt ends within 5 s. For a host name edited in Nastavení it can take resolution time plus 5 s per address.
  - It is still bounded, and nothing leaks. Cite: R5 (accuracy of doc comments on the seam).
- Cancel landing just after a successful greet (`session.rs:200-201`). If `cancel` runs after `greet` returned Ok but before the interrupt is cleared, it shuts down a socket that is live and locked, and `connect_scanner` returns Ok.
  - The next step sees the flag and returns `Cancelled`. `finish`'s FIN then fails at once instead of hanging (std sets `SO_NOSIGPIPE` on Apple and `MSG_NOSIGNAL` on Linux), and the scanner sees only the TCP close.
  - The same holds for any cancel after the lock was granted and before CAPA ended: no ESC/I-2 FIN reaches the scanner.
  - Verify in UAT that a Zkusit znovu right after such a cancel is not refused while the scanner still holds the lock. Cite: PROJECT_NOTES (hardware behaviour verified in UAT).
- Test name `cancelling_while_a_silent_scanner_is_greeted_shuts_the_socket_down` (`crates/scanner-ffi/tests/session.rs:614`) does not assert the shutdown it names.
  - Asserting that a read on `_silent` (`:625`) returns 0 (EOF) would pin it.
  - It is still valid as a timing test. Cite: B1.
- The Commit log in the handoff (line 123) ends with "(this commit)" with no hash again, the third round running. Cite: B2.
- Handoff § Questions (line 80): the stale "Choice for the design session … Nothing for S7a is built." paragraph now follows the A: answer, so it reads as current. Strike it. Cite: B2.
- R7: the PR body's `## What changed` could say that Zrušit now also interrupts connecting and greeting. Left for after the freeze. Cite: R7.

**Verdict: clean pass.** There are no blockers and no open security finding.
- The label stays `status:ready-for-uat`; the transition is a no-op.
- The PR body is left as it is (feature freeze).
- The PR stays a draft on the operator's instruction.
- S8 and the nits are at the operator's call.
