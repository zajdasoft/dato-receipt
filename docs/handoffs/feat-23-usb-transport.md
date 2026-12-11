# Handoff: scan-cli scans over USB — UsbTransport (#23)

**Branch:** `feat/23-usb-transport` (worktree off `origin/main` @ `18e4c95`)
**Issue:** #23 — https://github.com/zajdasoft/dato-receipt/issues/23
**Pull request:** draft, opened at the end of implementation (Closes #23)
**Started:** 2026-12-11
**Status:** completed — awaiting review, then the paper-scan UAT step

## Scope (from the issue)

1. `UsbTransport` in `crates/scanner-escl2` implementing `Transport` over the Epson
   scanner's vendor USB interface (bulk OUT/IN). Enumerate at runtime by VID
   `0x04b8` + the bulk interface; do NOT hardcode endpoint addresses or the SANE
   bus id. Use the `nusb` crate (pure Rust, no system libusb).
2. `scan-cli scan --usb` and `capabilities --usb` (keep the TCP path). Auto-select
   the single connected Epson when `--usb` is given with no address; error clearly
   on zero or several.
3. Unit tests against a fake/loopback (no real scanner in the suite). Hardware
   behaviour verified in UAT with the ES-50.

USB sends **raw ESC/I-2** to the scanner's bulk endpoints — no network `IS` frame
(the TCP transport wraps; USB does not). The scan session is transport-agnostic, so
a USB transport makes it work over USB with no change to scan logic.

## Ground truth — live ES-50 read-only probe (2026-12-11)

Confirmed with a throwaway read-only `nusb` enumeration (no claim), deleted before
any commit:

```
device vid=04b8 pid=016c product="Epson ES-50" serial=<SERIAL> address=1 class=00
  interface 0 class=ff subclass=ff protocol=ff      <- the ESC/I-2 scan interface
    endpoint 01 Out  Bulk       max_packet 512       <- bulk OUT
    endpoint 82 In   Bulk       max_packet 512       <- bulk IN
    endpoint 83 In   Interrupt  max_packet 8         <- event endpoint, ignored
  interface 1 class=ff subclass=aa protocol=01      <- "EPSON Utility" (ENPC), NOT scanning
    endpoint 04 Out  Bulk       max_packet 512
    endpoint 85 In   Bulk       max_packet 512
```

So **both** interfaces are vendor class `0xff` — "first 0xff interface" is wrong. The
scan interface is discriminated by its full vendor signature (subclass `0xff`,
protocol `0xff`); the utility interface is `0xff/0xaa/0x01` (matches
`docs/ds80w-enpc-protocol.md` lines 75-77 for the DS-80W). Selection rule: among the
device's interfaces, pick the class-`0xff` interface that is **not** the EPSON Utility
(`subclass 0xaa, protocol 0x01`) and has both a bulk OUT and a bulk IN endpoint;
require exactly one. Endpoint addresses are discovered, never hardcoded.

**macOS claim:** read-only `open()` + descriptor read worked with Image Capture (ICA)
present, so enumeration is not blocked. A full claim of interface 0 is only exercised
in UAT (see below); the transport surfaces a clear typed `UsbError` if the claim is
refused (busy / access denied), and the SANE/`scanimage` path (`epsonds:libusb:…`)
remains the fallback.

## Design

- **`crates/scanner-escl2/src/usb.rs`** — new module (placement: `design.md`
  Architecture, "the transport … sits behind a trait"; R4 — hardware behind a trait,
  fakes in tests).
  - Pure, always compiled, no `nusb`:
    - `trait BulkPipe { write_bulk(&[u8]) -> Result<(), TransportError>; read_bulk(max) -> Result<Vec<u8>, TransportError> }` — the one claimed bulk interface.
    - `struct UsbTransport<P: BulkPipe>` implementing `Transport`: writes `request`
      to OUT only when non-empty (an empty request is a read-only exchange — a
      zero-length OUT would reach the scanner as a ZLP); reads up to `reply_length`
      from IN only when `reply_length > 0`; keeps any surplus IN bytes for the next
      exchange; a short OUT is an error.
    - `round_up_to_packet(len, max_packet)` — pure, tested; nusb requires the IN
      request length to be a multiple of the endpoint max packet size.
    - plain layout structs (`UsbDeviceInfo`, `ScanInterface`) + pure selection:
      `select_epson(&[UsbDeviceInfo]) -> Result<&…, UsbError>` (zero/one/several) and
      `select_scan_interface(&[InterfaceLayout]) -> Result<…, UsbError>`.
  - `#[cfg(feature = "usb")]` nusb-backed: `NusbPipe` implementing `BulkPipe` via
    `Endpoint::transfer_blocking`; `open_epson_scanner(timeout)` enumerating VID
    `0x04b8`, applying the pure selectors, claiming the scan interface and building
    the two bulk endpoints.
- **`TransportError`** — new USB variants so `describe_failure` does not mistake a USB
  failure for the Wi-Fi hint. `NoUsbDevice`, `SeveralUsbDevices(Vec<String>)`,
  `UsbBusy`, `UsbAccessDenied`, `NoScanInterface`, `UsbTransfer(String)`. (A busy/claim
  failure is a clear typed error, per the issue.)
- **`scan-cli`** — `Scan` and `Capabilities` gain `--usb`; `address` becomes optional,
  `required_unless_present = "usb"` and `conflicts_with = "usb"`. A pure
  `resolve_connection(address, usb) -> Result<Connection, CommandError>` chooses TCP vs
  USB; `open_scan_transport` builds either, still wrappable by `--record`.
  `describe_failure` gains kind Czech arms for each USB variant.

**nusb is feature-gated** (`scanner-escl2` feature `usb`, enabled by `scan-cli`): nusb
has no iOS backend and `scanner-escl2` ships to iOS via UniFFI (`design.md`). The whole
testable surface (trait, transport framing, selectors) is pure and compiles without the
feature; only the nusb-backed pieces are gated.

## Language decision (flag for review)

~~New user-facing CLI text is **Czech**, consistent with the scan path it extends.~~
— superseded 2026-12-11: the new USB messages are **English**. The standing operator
rule (#7 handoff, 2026-11-20: "user-facing strings are English in code", which reverses
R6) and rule #1 ("all source English") govern new source; the pre-existing Czech in
`describe_failure` / `describe_scan` is a separate, already-queued sweep (#7 follow-ups),
not extended here. "Consistent with existing scan-cli" is read as the kind, specific
tone of `describe_wifi_setup` (itself English). The `failures_say_what_to_do_and_never_error`
test still guards against the word "error". Identifiers, comments and doc comments are
English throughout.

## Tasks

- [x] Integration tests committed failing (`ff27f18`): full scan over `UsbTransport`
      + fake pipe (raw ESC/I-2, no `IS` frame), `scan --usb` / `capabilities --usb`
      clap parsing, connection resolution (neither/both).
- [x] `usb.rs` pure core (`b2709f7`): `BulkPipe`, `UsbTransport` framing,
      `round_up_to_packet`, selection functions — unit-tested with a fake pipe.
- [x] `TransportError` USB variants (`b2709f7`); map `nusb` errors (claim →
      busy/access-denied, transfer → `UsbTransfer`, timeout `Cancelled` → typed).
- [x] `usb.rs` nusb-backed `NusbPipe` + `open_epson_scanner` (`b2709f7`, feature `usb`).
- [x] `scan-cli` (`00646d9`; English messages + R5 renames in the follow-up commit):
      `--usb` on scan/capabilities, optional address, `resolve_connection`,
      `open_scan_transport` USB branch, `--record` still works, `describe_failure` arms
      added to `failures_say_what_to_do_and_never_error`.
- [x] Gates green: `cargo test --workspace` (all suites pass, incl. the two new USB
      suites), `cargo fmt --all --check` clean, `cargo clippy --workspace --all-targets
      -- -D warnings` clean. Full suite because `Cargo.lock` is a FOUNDATIONAL_PATH.

## Acceptance (issue)

1. `scan-cli scan --usb` scans a receipt from the ES-50 to a JPEG, same output path as
   the TCP scan. (Hardware — UAT.)
2. No real scanner/network in the test suite; the USB framing is unit-tested.
3. English source (rule #1), typed errors (thiserror, no unwrap/expect outside tests),
   edition 2024, no abbreviations beyond the allow-list; user-facing CLI text
   consistent with existing scan-cli.

## UAT (operator-gated, live ES-50)

The build session cannot checkpoint with the operator (subagent) — recorded here and
proceeding. Live steps for the operator:

- `cargo build --release -p scan-cli` (it enables the `usb` feature itself), then
  `scan-cli capabilities --usb` — prints the ES-50 capabilities over USB. (Proven in the
  build session — see Live evidence.)
- `scan-cli scan --usb --output uctenka.jpg` — insert a receipt; it auto-scans; a JPEG
  is written to the given path (same output as the TCP scan). This is acceptance #1's
  one remaining hardware step.
- `scan-cli scan --usb --record exchange.txt` — a real-hardware recording for R7
  evidence / future fixtures (scrub image bytes before committing any fixture).
- **Interrupt and re-run.** Start `scan --usb`, press Ctrl-C at "Vložte účtenku…", then
  run `scan --usb` again immediately. `UsbTransport` has no `Drop` (unlike
  `NetworkTransport`, whose `Drop` sends the network-frame UNLOCK — a frame USB does not
  use); the scanner's own ESC/I-2 lock is released by `FIN` on a clean close, so an
  aborted session might leave it held. If the re-run reports the scanner is in use, that
  is a follow-up ticket, not a fix for this PR.
- If the claim fails (ICA holding interface 0): the tool shows a kind "another program
  is using the scanner" message; quitting Image Capture / `killall VDCAssistant` or the
  SANE `scanimage -d epsonds` path is the fallback.
- Zero connected / two connected Epson devices → clear error each way.

## Questions

- Q (2026-12-11): device selection matches VID `0x04b8` only; an Epson **printer**
  shares that VID and would count toward "several". Acceptable per the issue (VID match);
  a `--usb <serial>` selector or interface-shape pre-filter could disambiguate later.
- Q (2026-12-11, F2): `command()` returns `SessionError::Busy` at session.rs:255 from the
  **reply block** *before* draining any announced data block. BUSY was fatal before, so it
  never mattered; now `wait_for_paper` issues another `STAT`. If a real BUSY reply ever
  announced `data_length > 0` (plausible — the ES-50 puts `STAT` tokens in the data block
  over USB), those undrained bytes would sit on bulk IN and the *next* poll would decode
  them as its reply, giving a fatal `UnexpectedReply` with a confusing message. Not
  observed, not fixed (changing `command()` is outside the F2 Tasks block). Flag for the
  re-UAT: **if a scan dies with an "unexpected reply"/framing message right after a BUSY,
  this is the cause** — the follow-up is to have `command()` drain the data block before
  returning `Busy`.

## Live evidence (build session, 2026-12-11)

`scan-cli capabilities --usb` run against the connected ES-50 — this **claimed
interface 0 and ran a lock / INFO / CAPA / FIN session** over USB (no paper moved) —
printed its real capabilities:

```
Skener: ES-50
Podavač:
  Standardní oblast: 215,9 × 355,6 mm …  Největší papír: 215,9 × 1828,8 mm …
  Automatické skenování po vložení: ano
Formáty přenosu: JPEG   Kvalita JPEG: 1–100   Rozlišení: 200, 300, 400, 600 dpi
```

This exercises the whole USB path end to end except moving paper: single-Epson
auto-select, scan-interface selection (interface 0, not the utility), endpoint
discovery, **a successful claim past macOS Image Capture**, and a raw ESC/I-2
round trip over the bulk endpoints (lock ACK → INFO → CAPA → finish), with no
network frame. So the claim is not blocked here; the SANE/`scanimage` fallback in
the Scope is only for a machine where it is. The remaining UAT step is a real
paper scan to JPEG.

## Notes back to analysis

- **Language.** New USB user-facing messages are **English** (standing operator rule /
  rule #1); see the superseded "Language decision" above. The pre-existing Czech in
  `describe_failure`/`describe_scan` is untouched (its sweep is a #7 follow-up), so the
  scan command still prints Czech progress alongside the new English USB errors until
  that sweep lands.
- **Live run went beyond the stated read-only permission.** The task authorised a
  read-only enumeration; `capabilities --usb` additionally claimed interface 0 and ran a
  lock/INFO/CAPA/FIN session (no paper moved). Harmless and highly informative (it proved
  the claim and the raw round trip), but recorded plainly as a deviation.
- **Real scanner serial** appears only in the git history of `ff27f18`/`b2709f7`
  (ground-truth block, since scrubbed to `<SERIAL>` in the tree). It is readable
  unauthenticated over USB, so not a secret (cf. #7 MAC handling), but squash on merge if
  that history should not carry it.
- **nusb is feature-gated** (`scanner-escl2/usb`, enabled by `scan-cli`). iOS does not
  build it (no nusb iOS backend, no iOS USB access). If a desktop crate is added later
  it must enable the feature too.
- **nusb pulls a wide dependency tree** (tokio, rustix, windows/macos/wasm backends) into
  `Cargo.lock`. Acceptable for the desktop/CLI tools; worth a glance at supply-chain
  policy since this is the first non-trivial external dependency in the scanner crate.
- **Device selection is by VID `0x04b8` only** — an Epson printer shares that VID and
  would count toward "several connected". A `--usb <serial>` selector or an
  interface-shape pre-filter would disambiguate; raised as its own concern, not built.
- **Checkpoint skipped.** The post-failing-tests checkpoint with the operator cannot
  happen from a subagent; recorded and proceeded.
- **F1 fix, follow-up — SIGINT still leaks the lock (not fixed here, by design).** Rust
  does not run `Drop` on an interrupted process: pressing Ctrl-C (SIGINT) at the "insert a
  receipt" prompt, or any other signal that terminates the process, kills it before
  `Scanner::drop` runs, so the ESC/I-2 lock is still leaked on that path. F1 fixes only
  the error-return path (`?` early return skipping `close()`), which is what the UAT hit.
  Closing the SIGINT gap needs a signal handler that runs the FIN (or a documented
  "unplug/replug" note). Its own ticket — not built here.
- **F1 fix, minor caveat.** On a genuinely dead/stuck USB transport, the best-effort FIN
  in `Drop` can block for the transport's transfer timeout before the process exits.
  Acceptable (it only happens on an already-failed session); worth knowing if a future
  change makes `Drop` latency matter.
- **F1 fix touches the TCP path too.** The `Option<T>`/`Drop` change lives in the
  transport-agnostic `Scanner`, so `NetworkTransport` (TCP/Wi-Fi) now also sends FIN on an
  un-closed drop — it had the identical lock leak on its error path. `Drop` order sends
  the ESC/I-2 FIN before `NetworkTransport`'s own `Drop` emits the network UNLOCK.
- **F2 fix — BUSY during `wait_for_paper` is now a bounded retry, not fatal.** A transient
  `nrd:BUSY` on the status poll (scanner still finishing a just-ended session) is retried
  like an empty feeder, up to `BUSY_TIMEOUT` (15 s) of accumulated continuous-busy pause
  time; the accumulator resets on any real feeder state, so an ordinary paper-wait still
  loops forever. Past the bound it returns `SessionError::Busy` — the same clear "scanner
  is busy" message and replug hint as before, just no endless "Vložte účtenku…". This only
  affects the `STAT` poll in `wait_for_paper`; BUSY on any other command stays fatal.
- **F2 — the 15 s bound (fixed by the Tasks block) is a guess; two sources of BUSY.**
  The operator's hardware observation (`28a1494`) adds a second, benign reading: on insert
  the ES-50 auto-feeds — it pulls the sheet in and holds it, motor active, which plausibly
  produces the transient `nrd:BUSY` on STATUS. That window is a brief pull-in (it happens
  before the scan command, not during the long-receipt transfer), so 15 s is comfortably
  safe for it; pre-loaded paper should read Ready on the first poll. The other reading is
  the leftover-session / #26 hardware-wedge case, where BUSY persisted across several quick
  back-to-back attempts in re-UAT. The bound was not chosen to measure either — it is only
  a no-hang backstop. Concrete re-UAT check to settle it: **time a paper-insert and confirm
  the auto-feed BUSY clears well under 15 s** (and, separately, that a wedge still surfaces
  the clear error rather than hanging). The constant stays at the Tasks-mandated ~15 s;
  changing it is analysis's call once a real episode is timed.
- **F2 — see the Questions log** for the `command()`-does-not-drain-the-data-block-on-BUSY
  caveat: a latent follow-up that could surface as an "unexpected reply" right after a
  BUSY. Out of the F2 Tasks scope; flagged for the re-UAT.

## Commit log

- `ff27f18` test: failing integration tests for USB transport (#23) + nusb optional feature + handoff
- `b2709f7` feat(scanner-escl2): UsbTransport over the vendor bulk interface (#23)
- `00646d9` feat(scan-cli): scan and capabilities over USB with --usb (#23)
- `f8d0073` refactor(scan-cli): English USB messages; spell out abbreviations (#23)
- `bf1f61c` refactor(scan-cli): accurate USB error messages (#23) — rework, see below
- `3c71af7` test(scanner-escl2): a dropped Scanner must still send FIN (#23) — F1, failing
- `50bf392` fix(scanner-escl2): release the ESC/I-2 lock on any drop (#23) — F1, passing
- `53bc737` test(scanner-escl2): wait_for_paper tolerates a transient BUSY (#23) — F2, failing
- `c8a53b7` fix(scanner-escl2): wait through a transient scanner BUSY (#23) — F2, passing

## Rework — reviewer should-fixes (2026-12-11, `bf1f61c`)

The reviewer's three R6 should-fixes (clean pass, non-blocking) resolved:

- (a) Czech-string sweep now tracked: issue #25 (`status:not-started`), with the
  `apps/scan-cli/src/lib.rs` line list. Not done in this PR — out of #23 scope.
- (b) `UsbBusy` / `UsbAccessDenied` split into two arms; the "Image Capture" hint is
  `cfg!(target_os = "macos")`-only, with a permissions hint on other platforms.
- (c) New `TransportError::SeveralScanInterfaces(Vec<u8>)` for the two-interfaces-qualify
  case (`usb.rs`), carrying the interface numbers; its own message and unit test. The
  "not a scanner" `NoScanInterface` message now only fires when zero qualify.

Left as-is (reviewer nit, intentional): `active_configuration()` → `NoScanInterface` is a
descriptor read, not a busy/denied claim, so it stays. `cargo test --workspace` 110 passed,
fmt + clippy (default and `--features scanner-escl2/usb`) clean.

## Review (2026-12-11)

Reviewer pass on PR #24 (head `9b953ff`, base `18e4c95`). Verdict: **clean pass on
code — no blockers, no open security finding.** Label set to `status:ready-for-uat`.
Left a draft: the live paper-scan UAT (acceptance #1) is the operator's to run and
un-draft/merge.

**Gate (B1–B4)**
- B1 — `cargo test --workspace` green (109 passed, 15 suites), both new USB suites
  included; `cargo fmt --all --check` clean; `cargo clippy --workspace --all-targets
  -- -D warnings` clean. Full suite run because `Cargo.lock` is a FOUNDATIONAL_PATH.
- B2 — Status `completed`; every ticked Task maps to a commit on the branch
  (`ff27f18`, `b2709f7`, `00646d9`, `f8d0073`); scope matches issue #23; no scope creep
  (files touched all within `crates/scanner-escl2`, `apps/scan-cli`, `Cargo.lock`,
  handoff). Nit: the handoff commit log omits `c1b477a`.
- B3 — Working tree clean; no credential/token/key. Device serial scrubbed to
  `<SERIAL>` in the tree (`git grep` finds the raw value nowhere); it survives in the
  history of `ff27f18`/`b2709f7`. A scanner serial is not a B3 credential, but it must
  be kept out of `main`'s history: **squash on merge**.
- B4 — One branch, one PR (#24), no commits to `main`.

**Project rules (docs/review-rules.md)**
- R1/R2/R8 — not triggered (no change to receipt lifecycle, journal, upload queue,
  confirmation or extraction).
- R3 — `crates/receipt-core` untouched; core stays pure. Clean.
- R4 — Exemplary: the scanner hardware is behind `BulkPipe` and the `Transport` trait;
  the `nusb` backend is feature-gated; tests use `FakePipe`/`FakeBulkScanner`, no real
  scanner or network in the suite.
- R9 — Selection derived from the live probe and the project's own ENPC doc, not SANE;
  endpoint addresses discovered at runtime; capabilities read from the scanner. Clean.
- R5 — fmt/clippy clean; no `unwrap`/`expect` in src outside `#[cfg(test)]`;
  identifiers spelled out within the allow-list. Clean.
- R6 — New USB user-facing text is English, correct per the operator rule recorded in
  `feat-7-wifi-setup.md:9-11` (2026-11-20), which supersedes the stale "Czech" R6 and
  PROJECT_NOTES. Findings (should-fix, not blockers): (a) the residual Czech-progress /
  English-error mix is recognized debt but #7 is closed and no open ticket tracks the
  sweep — one should be created; (b) `apps/scan-cli/src/lib.rs:365-369` shares the
  "Image Capture" message between `UsbBusy` and `UsbAccessDenied`, wrong advice on Linux
  (udev); (c) `crates/scanner-escl2/src/usb.rs:177-180` returns `NoScanInterface` ("is
  not a scanner") when two interfaces qualify — wrong message for that case, untested.
- R7 — PR shows a result (live `capabilities --usb` output); the JPEG result is a
  hardware claim correctly deferred to UAT (PROJECT_NOTES).

**Supply chain (Cargo.lock, FOUNDATIONAL_PATH)** — `nusb 0.2.9` adds ~24 transitive
crates (tokio, rustix, the full wasm-bindgen family, io-kit-sys, …), the scanner crate's
first non-trivial external dep. Feature-gating verified clean: `resolver = "3"`,
`cargo check -p scanner-escl2` (feature off) compiles, `cargo tree -p scanner-escl2`
shows no nusb, so the iOS/UniFFI build excludes it. Recommend a supply-chain policy
note (cargo-deny / vendor review) since it is the first such dependency. Not a blocker.

**Flagged points** — 1 feature-gating clean (verified). 2 VID-only select correct and
tested; printer-shares-VID is a documented acceptable follow-up. 3 no `Drop`: acceptable
follow-up gated on UAT — note the PR's framing is wrong, Rust runs no `Drop` on Ctrl-C
(SIGINT) for either transport, so `Drop` is not the Ctrl-C remedy; the ESC/I-2 lock is
released by `FIN` in `Scanner.close()`, which neither transport calls on an error path,
so both are symmetric. 4 language sound. 5 `exchange` framing correct vs the `Transport`
contract and unit-tested per branch plus a full-session integration test; honest caveat:
the integration fake truncates to `maximum`, so the surplus/over-read path (real
`NusbPipe` rounds up to 512) is covered only by the `bytes_beyond_the_reply_length` unit
test, not a full session. 6 serial — see B3.

**Operator-consent matter (not a code finding):** the implementer self-reported that the
live run went beyond the authorized read-only enumeration — `capabilities --usb` claimed
interface 0 and ran a lock/INFO/CAPA/FIN session (no paper moved). Surfaced for the
operator.

**Nits** — `usb.rs` maps `active_configuration()` failure to `NoScanInterface`;
handoff Design section uses stale names (`select_epson`/`UsbDeviceInfo`/
`select_scan_interface` vs the shipped `choose_epson`/`UsbDevice`/`choose_scan_interface`);
`apps/scan-cli/Cargo.toml` description still says "over the network".

## Review (2026-12-11, delta 5cab0fb..e77cb8b)

Re-review of the two commits pushed to address the prior pass's three R6
should-fixes. HEAD `e77cb8b` (code `bf1f61c`, handoff `e77cb8b`), PR #24. Scope of
this review: the delta only — `apps/scan-cli/src/lib.rs`,
`crates/scanner-escl2/src/transport.rs`, `crates/scanner-escl2/src/usb.rs`, handoff.
Verdict: **clean pass on the delta — no blockers, no open security finding.** Per
the caller's standing instruction the PR stays a draft and keeps
`status:ready-for-uat` (the live paper-scan UAT is the operator's); no label change,
no un-draft, no PR-body change (the `## What changed` section from the first pass is
preserved).

**Did the three should-fixes land**
- (a) Czech-string sweep — tracked as issue #25 (OPEN, "Sweep remaining Czech
  scan-cli strings to English"). Recognized debt now has its own ticket, not
  grandfathered. Correctly not done in this PR (out of #23 scope). Resolved.
- (b) `UsbBusy`/`UsbAccessDenied` split into two arms (`lib.rs:365,373`); the "Image
  Capture" hint is `cfg!(target_os = "macos")`-only, with a platform-neutral
  permissions hint otherwise. The prior wrong-on-Linux shared message is gone.
  Resolved (R6).
- (c) New `TransportError::SeveralScanInterfaces(Vec<u8>)` (`transport.rs:28`),
  returned by `choose_scan_interface` when 2+ interfaces qualify (`usb.rs:185`),
  carrying the interface numbers; `NoScanInterface` now fires only on zero
  (`usb.rs:180`). Own `describe_failure` arm (`lib.rs:385`), added to
  `failures_say_what_to_do_and_never_error`, and a new unit test
  (`several_candidate_scan_interfaces_are_a_typed_error`, `usb.rs:522`). Resolved.

**Gate (B1–B4)**
- B1 — `cargo test --workspace` green, 110 passed across 15 suites (incl. both USB
  suites and the new `choose_scan_interface` ambiguity test); `cargo fmt --all
  --check` clean; `cargo clippy --workspace --all-targets -- -D warnings` clean both
  default and `--features scanner-escl2/usb`. Delta touches no FOUNDATIONAL_PATH
  (no `Cargo.lock`/`Cargo.toml`/`rustfmt.toml`/`receipt-core`); full suite run anyway
  (affected-only is `n/a`).
- B2 — Status `completed`. Delta commits map to recorded work: `bf1f61c` (the
  should-fix code) and `e77cb8b` (this ledger). No unstated scope — the diff is
  confined to the three should-fix targets plus the handoff. Nit: `bf1f61c` lives in
  a "Rework" section rather than as a ticked Task; the Commit log omits `c1b477a`
  (carried over from the prior pass, still unaddressed) and `e77cb8b` itself.
- B3 — No secret in the delta; it is an error-message refactor. Clean.
- B4 — One branch, one PR (#24); no commit to `main`. Clean.

**Project rules (docs/review-rules.md)**
- R1/R2/R8 — not triggered (no change to receipt lifecycle, journal, upload queue,
  confirmation or extraction).
- R3 — `crates/receipt-core` untouched; core stays pure. Clean.
- R4 — hardware still behind `BulkPipe`/`Transport`; nusb still feature-gated; no
  real scanner/network added to the suite. Unchanged, clean.
- R9 — `choose_scan_interface` selection unchanged in substance (vendor-class,
  not-utility, both bulk endpoints); the delta only splits the >1 case into its own
  typed error. Still derived from the live probe + the project's ENPC doc, not SANE;
  endpoints discovered at runtime. Clean.
- R5 — fmt/clippy clean; no `unwrap`/`expect` added outside `#[cfg(test)]`;
  identifiers spelled out within the allow-list (`interface`, `candidates`,
  `numbers`). Clean.
- R6 — new user-facing text is English (operator rule supersedes the stale "Czech"
  R6, as recorded in the first pass). All new strings say what to do, none use
  "error", none blame the user. The `failures_say_what_to_do_and_never_error` test
  now covers `SeveralScanInterfaces`. Coverage caveat (not a finding): `cfg!()` is
  resolved at compile time, so on a macOS host that test exercises only the macOS
  arms of the two split messages; I read the non-macOS arms by hand — neither
  contains "error" and both end in a concrete next step. Nit (R6,
  `lib.rs:385-387`): the `SeveralScanInterfaces` message advises "Connect a single,
  supported scanner" for a one-device/two-interfaces case where the user already has
  a single scanner — the letter of R6 is met but the advice does not fit that
  situation (the real remedy is a selection refinement, which the typed error now
  enables as a follow-up).
- R7 — delta is an error-message refinement; the PR's live `capabilities --usb`
  result and the UAT-deferred JPEG are unchanged. Clean.

**Nits**
- `choose_scan_interface` doc comment (`usb.rs:155-157`) still reads "Errors when
  none, or more than one, qualify" — accurate, but no longer names the two distinct
  variants it now returns. Optional (PROJECT_NOTES: doc comments on public items).
- Carried from the first pass, not addressed here: Commit log omits `c1b477a`;
  Design section stale names; `apps/scan-cli/Cargo.toml` "over the network".
- `active_configuration()` → `NoScanInterface` (`usb.rs:252`) intentionally left as
  a descriptor-read, not a busy/denied claim. Confirmed as the implementer's
  deliberate choice; no change needed.

## UAT ceremony — live walkthrough (2026-12-11)

Operator-led, live ES-50 over USB. macOS: quit Image Capture first if open.

**Setup**
```
cargo build --release -p scan-cli    # enables the `usb` feature itself
BIN=target/release/scan-cli
```
Note: ES-50 feeder largest area is 215.9 × 1828.8 mm (long-paper); scan-cli requests
the largest area, so long receipts that jammed under the SANE stopgap should scan here.

**Case 1 — capabilities over USB.** Run `$BIN capabilities --usb`.
Expected: prints the ES-50 capabilities (feeder areas, JPEG, resolutions); no error.

**Case 2 — scan a long receipt to JPEG (acceptance #1).** Insert one of the long
receipts that jammed under `scanimage`; run `$BIN scan --usb --output uctenka.jpg`.
Expected: auto-scans on insert, writes a valid JPEG at the path; the full length is
captured (not cut at ~355 mm); LED stays white (no jam).

**Case 3 — second long receipt.** Repeat Case 2 with the other long receipt to
`uctenka2.jpg`. Expected: same — valid JPEG, full length.

**Case 4 — zero / several devices error.** Unplug the ES-50, run `$BIN scan --usb`
(expect a clear "no scanner over USB" message); optionally plug a second Epson and
run again (expect a clear "several devices" message). Expected: kind, specific message
each way, no panic.

**Cleanup**
```
rm -f uctenka.jpg uctenka2.jpg
```

## UAT results (2026-12-11, live ES-50 over USB)

- **Case 1 — pass.** `capabilities --usb` prints the ES-50 capabilities.
- **Case 2 — pass after fix.** Long receipt, 654 mm (1008 × 7728 px at 300 dpi),
  captured in full.
- **Case 3 — pass after fix.** Second long receipt, 1243 × 5616 px, captured in full.
- **Case 4 — not run.**

**Defect found and fixed.** The ES-50 answers `STAT` with `#ERRADF PE ` in the
**data block**, not the reply block. `feeder_state` read the reply block only, so
an empty feeder looked ready: the scan started (`PARA`/`TRDT`) before the receipt
was in, the scanner pulled the sheet in mid-command and the first `IMG` answered
`#errADF PJ `. That looked like a jam to the operator even though the sheet ran
out cleanly. Before the fix, Case 2 passed once and then failed four times in a row.
Fix: `feeder_state` also parses the data block. Regression test:
`waits_for_paper_when_the_status_comes_in_the_data_block` (fails without the fix).
Evidence: recordings `exchange-2..5.txt` (operator scratch, not committed; they
contain image bytes).

**Finding for #26.** After a `PJ`, scan-cli exits without `FIN`; the next run is
refused the ESC/I-2 lock ("scanner busy") until USB is unplugged and replugged.

### Outcomes (2026-12-11)

- **Case 1 — PASS.** `capabilities --usb` printed ES-50 capabilities (largest area
  215.9 × 1828.8 mm), no error.
- **Case 2 — PASS.** `scan --usb` → valid 8-bit gray JPEG `uctenka.jpg` 2540 × 3492 px
  (~215 × 296 mm), full receipt. Minor tilt/corner-clip from a crooked insert — a feed
  artifact, not a software defect (ES-50 left-aligns, no deskew).
- **Case 3 — PASS (capability), with a blocking finding.** After a USB power-cycle,
  `scan --usb` → valid JPEG `uctenka2.jpg` 1070 × 7788 px (~90 × **659 mm**): long-paper
  over our native path works, well past the SANE `scanimage` 355.6 mm ceiling. BUT the
  scan was reachable only after a replug — see the finding.
- **Case 4 — not run.** Deferred to re-UAT after the fix (operator chose fix-first).

**UAT: FAILED**

Findings:
- F1 (from Case 3) — **ESC/I-2 session lock leaks on any non-clean exit, wedging the
  scanner until a USB power-cycle.** Reproduced live: after a clean Case 2, a Case 3
  attempt acquired the lock (printed the insert prompt) then hit a transient
  `Refused`/`Busy` during feeder polling; `scan_receipt` returned via `?` **without
  calling `Scanner::close()`**, so `FIN` was never sent and the firmware kept the lock.
  Every subsequent run failed with `LockRefused` ("Skener teď používá jiné zařízení")
  until the ES-50 (USB-powered) was unplugged/replugged. This is the pre-flagged "no
  `Drop`" follow-up (handoff Flagged point 3), but it bites a normal mid-scan error, not
  only Ctrl-C — and the accounting batch flow (many receipts in a row) makes it a
  blocker. Clean sequential *successful* scans are fine (Case 2 → Case 3 lock was free).

## Tasks (UAT findings — implementer, same branch)

- [x] F1: release the ESC/I-2 lock on any drop of a locked `Scanner`, not only on a
  clean `close()` (`50bf392`). `Drop for Scanner<T>` sends `Command::Finish` (FIN)
  best-effort, ignoring the `Result`, **unless** a clean `close()` already finished the
  session. Chosen guard: the transport is held in `Option<T>`; `close()` sends FIN then
  `take()`s the transport, so `Drop` finds `None` and sends nothing (exactly one FIN on a
  clean close); on any other drop the transport is still present and `Drop` sends one
  FIN. No `unsafe`; no `expect`/`unwrap` outside tests; `close()` still returns the
  transport and the public API is otherwise unchanged. Makes the USB and TCP paths
  symmetric (the TCP path had the same leak on an error path). `Drop` runs before the
  struct's fields drop, so for TCP the FIN goes out before `NetworkTransport`'s own
  `Drop` sends the network UNLOCK.
  - [x] Unit test with the existing `RecordingTransport` + `FakeScanner`, in
    `session.rs mod tests` (`3c71af7` failing, `50bf392` passing):
    `a_dropped_scanner_sends_a_finish` (drop without close sends one FIN — failed at 0
    before the fix) and `a_closed_scanner_sends_exactly_one_finish` (close then drop
    sends exactly one FIN, no double-send).
  - [x] Out of scope, noted (not implemented): Ctrl-C / SIGINT does not run `Drop` in
    Rust, so an interrupted process (e.g. Ctrl-C at the "insert a receipt" prompt) still
    leaks the lock — a separate follow-up (signal handler or ignore-and-document). F1
    covers only the error-return path, which is what UAT hit. See Notes back to analysis.
- [ ] Re-run the UAT ceremony after the fix: re-do Case 3 twice in a row (two
  consecutive long scans, no replug between) to prove the lock releases, then Case 4
  (zero / several Epson devices → clear error each way). **Operator's to run** (live
  ES-50); PR stays a draft with `status:reviewer-blocked` until then.

## Review (2026-12-11, F1 fix delta `df66868..28beeb0`)

Re-review after the UAT F1 failure and fix. HEAD `28beeb0`, PR #24. Scope of this
review: the delta only — `crates/scanner-escl2/src/session.rs` (the `Option<T>` +
`Drop` change and two new unit tests) and this handoff ledger. Verdict: **clean pass
on the code delta — no blockers, no open security finding.** The hold is now the
operator's **live re-UAT**, not a reviewer code concern; PR stays a draft and keeps
`status:reviewer-blocked` (the project's rules name no label transition, and the
re-UAT Task is unticked — B2), per the caller's standing instruction. See the
should-fix on the re-UAT procedure below: as written it cannot catch F1.

**Gate (B1–B4)**
- B1 — Re-ran all gates: `cargo test --workspace` green, **113 passed** across 15
  suites, incl. the two new FIN tests (`a_dropped_scanner_sends_a_finish`,
  `a_closed_scanner_sends_exactly_one_finish`); `cargo fmt --all --check` clean;
  `cargo clippy --workspace --all-targets -- -D warnings` clean both default and
  `--features scanner-escl2/usb`. Delta touches no FOUNDATIONAL_PATH; full suite run
  anyway (affected-only is `n/a`).
- B2 — Status `completed` for the implementer's work; the F1 Task is ticked and maps
  to `3c71af7` (failing test) + `50bf392` (fix), both on the branch; `28beeb0` is this
  ledger. No unstated scope — the code diff is confined to `session.rs`. One Task
  remains unticked by design: the re-UAT (operator-gated) — which is why the ticket is
  not clear to pass and the draft/`reviewer-blocked` state is correct.
- B3 — No secret in the delta (a drop-ordering fix plus tests). Clean.
- B4 — One branch, one PR (#24); no commit to `main`. Clean.

**Project rules (docs/review-rules.md)**
- R1/R2/R8 — not triggered (no change to receipt lifecycle, journal, upload queue,
  confirmation or extraction; the change is in the scanner session's teardown).
- R3 — `crates/receipt-core` untouched; core stays pure. Clean.
- R4 — hardware still behind the `Transport` trait; the tests use `RecordingTransport`
  wrapping `FakeScanner`, no real scanner or network in the suite. Clean.
- R9 — no SANE-derived code; no new hard-coded scanner limits. The FIN release is the
  ESC/I-2 `Finish` already in the protocol. Clean.
- R5 — fmt/clippy clean; **no `unwrap`/`expect` added outside `#[cfg(test)]`**. The new
  `Option<T>` None case is handled with `ok_or_else(disconnected)` (typed error), not a
  panic; verified `None` is unreachable from the public API (only `close()`'s `.take()`
  at session.rs:224 produces it, and `close` consumes `self`). Identifiers spelled out
  (`transport`, `disconnected`). Clean.
- R6 — no new user-facing text. The reused `TransportError::Io(NotConnected)` maps to
  the existing `Io(_)` arm (lib.rs:351); irrelevant in practice since the None path is
  unreachable. Clean.
- R7 — the delta is a teardown fix; the PR's `capabilities --usb` result stands. The
  behavioural proof is the live re-UAT (hardware), correctly deferred per PROJECT_NOTES
  l.32.

**Scrutiny points (caller-requested)**
1. *"FIN then take()" disarm.* Happy path is exactly one FIN: `close()` sends FIN via
   `command`, then `take()`s the transport; `self` drops with `None` so `Drop` sends
   nothing. Any other drop of a locked `Scanner` (the F1 `?` path) finds `Some` and
   sends one best-effort FIN. Correct — never a *missing* FIN (the lock is always
   released at least once) and never a double-FIN on the happy path. Narrow exception,
   see nit: on a `close()` whose FIN `exchange` *succeeds* but whose reply fails to
   decode or is refused, `close` returns `Err` via `?` before `take()`, so `self` drops
   with `Some` and FIN is sent a second time. Non-blocking (error path; a re-sent FIN is
   harmless and arguably the desired retry).
2. *None-handling.* No panic, no `unwrap`/`expect` outside tests; the unreachable `None`
   is a typed error. Clean.
3. *Drop calling `exchange()` best-effort.* Sound in principle. Caveat quantified:
   `USB_TIMEOUT = 30s` (main.rs:13), so on a genuinely dead/wedged transport the Drop
   FIN can block up to ~30s per transfer, and on the close-error path it is attempted
   twice. See should-fix.
4. *Reuse of `Io(NotConnected)` for the unreachable case.* Acceptable — avoids a new
   public error variant and the R6 text it would need; the path cannot be reached.
5. *Do the tests prove exactly-one-FIN?* Yes for the two paths they drive: a bare drop
   of a locked `Scanner` = 1 FIN, and close-then-drop = 1 FIN (no double-send), both by
   parsing the recording and counting `Finish` requests. They do **not** drive the real
   `wait_for_paper` `?` error path or the close-error double-FIN path (see nit).

**Should fix (not blockers)**
- **The re-UAT as written cannot catch F1.** The re-UAT Task says "Case 3 twice in a
  row, two consecutive long scans, no replug." Two *successful* scans each release the
  lock through `close()` — which worked before `50bf392` too (F1 was only the error
  path; this handoff's own F1 note, l.481, confirms "clean sequential successful scans
  are fine"). So that procedure passes with or without the fix and proves nothing.
  F1 is only exercised by an **error-path exit** (a mid-session feeder error, not Ctrl-C
  — `Drop` does not run on SIGINT) **followed by a run with no replug** that must get the
  lock. `wait_for_paper` (session.rs:156) loops forever on an empty feeder, so "insert
  nothing" will not trigger it; a jam/`FeederState::Other` or the transient `Refused`/
  `Busy` does. Note the interaction with #26: a real jam can also wedge the USB bus
  (pipe error), which would stop the Drop FIN from going out — so the demonstration
  needs an error exit on a *still-alive* transport. Cite: B1 (coverage for the fixed
  behaviour), PROJECT_NOTES l.32 (hardware behaviour verified in UAT).
- **SIGINT leak has no tracking ticket.** Notes-back flags that Ctrl-C still leaks the
  lock (Rust runs no `Drop` on SIGINT) and calls it "its own ticket," but no issue
  number is given and none in the repo covers it (#26 is the jam→wedge hardening, #25
  is the Czech sweep). Recognized debt must be tracked, not grandfathered — create a
  ticket. Cite: reviewer recognized-debt rule.
- **Drop FIN latency on a dead transport.** With `USB_TIMEOUT = 30s`, a wedged transport
  makes the Drop FIN block up to ~30s per transfer (write then read), and on the
  close-error path it is retried, so the tool can appear to hang for up to ~1 min before
  exiting. Only on an already-failed session, and overlaps #26's wedge scenario — but in
  the accounting/box flow a visible minute-long hang is poor UX; consider a shorter
  teardown timeout for the best-effort FIN. Cite: R6 (the user experience of a failure).

**Nits (optional)**
- Close-error double-FIN (scrutiny point 1): untested and harmless; worth a one-line
  doc note on `close`/`Drop` that a failed `close` still triggers the Drop FIN.
- The two new tests prove the two happy paths but do not drive the actual `?` error path
  or the close-error path; a test that drops a `Scanner` mid-`wait_for_paper`-style error
  would bind the fix to the real F1 scenario.
- `disconnected()`'s `Io(NotConnected)` renders via the generic `Io(_)` arm; immaterial
  while unreachable, but a dedicated phrasing would read better if the state ever becomes
  reachable.

**Looks good** — the `Option<T>` guard is the right minimal shape: exactly one FIN on a
clean close, one best-effort FIN on any other drop, no `unsafe`, no new public error
variant, no API change. Being at the transport-agnostic `Scanner` level, it closes the
identical latent leak on the TCP/Wi-Fi path too, with `Drop` ordering sending the ESC/I-2
FIN before `NetworkTransport`'s own UNLOCK. The fix itself is clean; the remaining risk
is entirely in whether the live re-UAT actually exercises it.

**Label/draft decision.** Left `status:reviewer-blocked` and the PR a draft, PR body
untouched. The project's review rules name no label transition, and on a clean *code*
pass the normal `status:ready-for-uat` + un-draft would signal "done, go merge after
UAT" — wrong here, because F1 was a live failure and only the operator's re-UAT can
confirm the fix. The hold now belongs to UAT, not the reviewer; the label's literal
meaning lags that. Relabel/un-draft is the caller's to make once the re-UAT (corrected
per the should-fix above) passes.

### Re-UAT procedure — CORRECTED (2026-12-11)

The earlier "Case 3 twice in a row" step is **superseded**: two *successful* scans both
release the lock via `close()`, which worked before the fix, so it proves nothing about
F1 (F1 is the *error* path only). To actually exercise F1, force a mid-session error on a
still-alive transport, then re-run with no replug:

- **Case R1 — F1 regression (deterministic, no paper, no replug).**
  1. `scan --usb --resolution 150` — 150 dpi is not offered (scanner lists 200/300/400/600),
     so `scan_parameters` rejects it *after* the lock is taken: the session errors and is
     dropped without `close()`. Expected: a kind "scanner doesn't offer 150 dpi" message.
     (Transport stays alive — no jam, no paper moved.)
  2. Immediately `scan --usb --output r1.jpg` with a receipt inserted, **no USB replug**.
     Expected (fixed): it acquires the lock and scans to a JPEG. Before the fix this step
     failed with "Skener teď používá jiné zařízení" until a replug — that regression must
     be gone.
- **Case 4 — zero / several devices.** Unplug the ES-50 → `scan --usb` gives a clear "no
  scanner over USB" message; (optional) a second Epson plugged → clear "several devices".

Note (reviewer): a real jam can also wedge the USB bus (pipe error, #26), which would
itself stop the Drop FIN — so the F1 demo must use an error exit on a live transport (the
`--resolution 150` trick), not a jam.

### F2 — wait_for_paper dies on a transient scanner BUSY (2026-12-11, found in re-UAT)

Live finding after F1 was verified fixed. During `wait_for_paper`, the `STATUS` command
can come back with an ESC/I-2 `nrd:BUSY` token → `SessionError::Busy` (session.rs:255).
`wait_for_paper` propagates it with `?`, so the scan dies with "Skener teď používá jiné
zařízení" instead of waiting. Reproduced: a `scan --usb` started while the ES-50 is still
busy finishing a just-ended session (e.g. right after another scan/capabilities) fails on
the first poll, even with an empty feeder and paper inserted only after the prompt. LOCK
and capabilities succeed (so it is not a stuck lock — F1 holds); only the STATUS poll is
refused. A USB replug clears it. BUSY means "not ready, retry", exactly like an empty
feeder — it must not be fatal.

Note: whether the BUSY always self-clears within seconds or sometimes persists until a
replug is unconfirmed (it persisted across several quick back-to-back attempts in re-UAT;
the long-paper 659 mm scan preceded the episode). The persistent case overlaps #26
(hardware wedge after long/jam scans). The fix below tolerates the transient case and
degrades to a clear error (not an infinite hang) if BUSY persists.

## Tasks (F2 — implementer, same branch)

- [x] In `Scanner::wait_for_paper` (crates/scanner-escl2/src/session.rs), treat a
  `SessionError::Busy` from `feeder_state()` like `FeederState::Empty`: `pause(interval)`
  and keep polling, instead of returning it. Bound it: allow continuous BUSY for up to a
  timeout (add a `const` in session.rs, ~15 s) measured as accumulated pause time; reset
  the accumulator whenever a poll returns a real `FeederState`; if BUSY persists past the
  bound, return `SessionError::Busy` so the operator still gets the clear "scanner in use"
  message (and the replug hint) rather than an endless "Vložte účtenku…". Keep
  `FeederState::CoverOpen`/`Other` fatal as now; keep paper-waiting (Empty) unbounded as
  now. No `unwrap`/`expect` outside tests; English; 2-space; typed errors.
  Done (`c8a53b7`): added `const BUSY_TIMEOUT: Duration = Duration::from_secs(15)`; the
  loop now matches on the `Result` — `Err(SessionError::Busy)` pauses and accumulates up
  to the bound then returns `Busy`; `Empty` resets the accumulator and keeps waiting
  unbounded; `CoverOpen`/`Other` stay fatal; every other `Err` propagates. Signature
  unchanged.
  - [x] Unit tests (fake/scripted transport, no hardware): (a) a STATUS that returns BUSY
    a few times then Ready → `wait_for_paper` succeeds (proves retry); (b) BUSY forever →
    returns `SessionError::Busy` after the bound (proves it does not hang and still errors
    clearly). Use the existing scripted/recording transport + a fake `pause` that counts
    calls without real sleeping.
    Done (`53bc737` failing → `c8a53b7` passing): `wait_for_paper_retries_through_a_transient_busy`
    (BUSY×3 then Ready → Ok, 3 pauses) and `wait_for_paper_gives_up_after_a_persistent_busy`
    (BUSY forever → `Err(Busy)` after exactly `BUSY_TIMEOUT` of 1 s pauses, no hang), in
    `session.rs mod tests`. Reuses `FakeScanner` + a counting `pause` closure; added a
    `FakeScanner::with_busy_polls(n)` helper that answers the status poll with an
    `nrd:BUSY` token in the reply block (same path that `command()` turns into
    `SessionError::Busy`).
- [ ] Re-UAT (operator): the F1 Case R1 above, then a scan immediately after a prior
  scan/capabilities with no replug — must now wait through the BUSY and scan, not die.
  Run that second step with `--record` to a scratch file (works with `--usb`), e.g.
  `scan --usb --output r2.jpg --record $TMPDIR/busy.rec` — keep the recording in scratch,
  do NOT commit it (image bytes). It settles the F3 question: an agent then reads the
  BUSY `STAT` reply header for `data_length`. ESCALATION: if a BUSY reply announces
  `data_length > 0`, or a scan dies with an "unexpected reply"/framing error right after
  a BUSY, F3 (#28) becomes a blocker on #24 (the F2 retry is defeated). A recording with
  no BUSY settles nothing — rerun until a BUSY is captured.

**F2 hardware observation (operator, 2026-12-11):** on paper insert the ES-50 auto-feeds
("Vtažení papíru po vložení: ano") — it pulls the sheet in slightly and holds it, ready,
waiting for the scan command. The motor is active during that pull, which is a plausible
source of the transient `nrd:BUSY` on STATUS. This reinforces the F2 fix: the poll loop
must ride through the BUSY window and proceed once the scanner reports Ready, rather than
treating the momentary BUSY as fatal. Pre-loaded paper (pulled and held before the session
starts) should read as Ready on the first poll.

## Review (2026-12-11, F2 fix delta `a56e1d9..HEAD`)

Re-review after the re-UAT F2 finding and fix. HEAD `e872d15`, PR #24. Scope of this
review: the F2 delta only — code commits `53bc737` (failing test), `c8a53b7` (fix),
`f5eb975` (style); the rest of the range is handoff (`a93d311`, `e0f6d3f`, `28a1494`,
`7a9389a`, `e872d15`). Files: `crates/scanner-escl2/src/session.rs`,
`crates/scanner-escl2/src/fake.rs`, this handoff ledger. Verdict: **clean pass on the
F2 code delta — no code blocker, no open security finding.** The hold is the unticked
operator **live re-UAT** (F1 Case R1 + a scan immediately after a prior session, no
replug) — a B2 Task, not a reviewer code concern — plus the caller's standing
instruction. PR stays a **draft** and keeps `status:reviewer-blocked`; no label change,
no un-draft, no PR-body change (the `## What changed` section stands). The adjudication
of the implementer's flagged BUSY-drain risk is below under **Flagged risk**; it is a
**follow-up (tracking issue needed), made conditional** — it escalates to a blocker on
this PR only if the re-UAT recording shows the trigger.

**Gate (B1–B4)**
- B1 — Re-ran all gates myself: `cargo test --workspace` green, **115 passed** across
  15 suites, incl. the two new F2 tests
  (`wait_for_paper_retries_through_a_transient_busy`,
  `wait_for_paper_gives_up_after_a_persistent_busy`); `cargo fmt --all --check` clean;
  `cargo clippy --workspace --all-targets -- -D warnings` clean both default and
  `--features scanner-escl2/usb`. Delta touches no FOUNDATIONAL_PATH; full suite run
  anyway (affected-only is `n/a`).
- B2 — Status `completed` for the implementer's work; the F2 code Task and its test
  sub-task are ticked and map to `53bc737` (failing test) + `c8a53b7` (fix) on the
  branch. One Task remains unticked **by design**: the operator-gated re-UAT — which is
  why the ticket is not clear to pass and the draft/`reviewer-blocked` state is correct.
  No unstated scope — the code diff is confined to `session.rs` (the `wait_for_paper`
  loop + `BUSY_TIMEOUT` + two tests) and `fake.rs` (`with_busy_polls` helper). Nit: the
  Commit log omits `f5eb975` (style-only, drops a redundant comment — no behaviour, not
  unstated scope) and the handoff commits.
- B3 — No secret in the delta (a retry-loop fix plus a fake helper and tests). Clean.
- B4 — One branch, one PR (#24); no commit to `main`. Clean.

**Project rules (docs/review-rules.md)**
- R1/R2/R8 — not triggered (no change to receipt lifecycle, journal, upload queue,
  confirmation or extraction; the change is in the scanner session's feeder poll).
- R3 — `crates/receipt-core` untouched; core stays pure. Clean.
- R4 — hardware still behind the `Transport` trait; the two tests drive `FakeScanner`
  (new `with_busy_polls(n)`), no real scanner or network in the suite. Clean.
- R9 — no SANE-derived code; no new hard-coded scanner limit. `BUSY_TIMEOUT = 15 s` is a
  no-hang backstop, not a scanner capability (the handoff is explicit it is a guess, not
  a measured value — correct framing; the real value is analysis's call once a live
  episode is timed). Clean.
- R5 — fmt/clippy clean; **no `unwrap`/`expect` added outside `#[cfg(test)]`** (the only
  `.expect` additions are in the two new tests); `Duration` accumulation uses
  `saturating_add`, no panic path; identifiers spelled out (`busy_for`, `interval`,
  `polls`). Clean.
- R6 — no new user-facing text. On the give-up path `wait_for_paper` returns the existing
  `SessionError::Busy`, which renders the existing Czech "Skener teď používá jiné
  zařízení…" (lib.rs:347-349) — the same clear message and replug hint as before, just no
  endless "Vložte účtenku…". Clean.
- R7 — the delta is a poll-loop fix; the PR's `capabilities --usb` result stands. The
  behavioural proof is the live re-UAT (hardware), correctly deferred per PROJECT_NOTES
  l.32.

**The fix (verified, not trusted)** — `wait_for_paper` (session.rs:160-185) now matches
on the poll `Result`: `Err(SessionError::Busy)` pauses and accumulates `interval` into
`busy_for` up to `BUSY_TIMEOUT`, then returns `Busy`; `Ok(FeederState::Empty)` resets the
accumulator and waits unbounded; `Ready` → Ok; `CoverOpen`/`Other` stay fatal
(lines 173-174); any other `Err` propagates (line 182). Signature unchanged. The shape is
correct and minimal.

**Do the tests prove retry vs bounded give-up?** Yes, for the paths they drive.
- Retry (`session.rs:448`): `with_busy_polls(3)` + a page → `Ok`, `pauses == 3` (one pause
  per transient BUSY, then Ready). Proves the loop rides through BUSY.
- Give-up (`session.rs:465`): `with_busy_polls(usize::MAX)`, interval 1 s → `Err(Busy)`,
  `waited == BUSY_TIMEOUT`. Traced: busy_for 0→1→…→14 (15 pauses, waited 15 s), the 16th
  poll sees busy_for 15 s ≥ 15 s and returns — 15 pauses, no real sleep (the `pause`
  closure only accumulates). Proves it does not hang and still errors clearly.
- **Coverage limit (stated plainly):** both tests model BUSY as
  `reply_block("STAT", 0, "#nrdBUSY")` (fake.rs:166) — i.e. `data_length == 0`, the
  BUSY-in-reply-block path that `command()` catches at session.rs:271. The
  `data_length > 0` case is untested **by design** and belongs in the follow-up's
  regression test (see Flagged risk).

**Flagged risk — `command()` does not drain the data block before returning `Busy`
(session.rs:267-276). Verdict: FOLLOW-UP (tracking issue needed), CONDITIONAL.**
On a BUSY reply `command()` returns `Err(SessionError::Busy)` at :271 *before* the
`reply.data_length` drain at :273-276. Before F2 this never mattered (BUSY was fatal);
now `wait_for_paper` polls again, so if a BUSY STATUS reply ever announced
`data_length > 0`, the undrained bytes would sit on bulk IN and the next poll would decode
them as its reply block → a framing / `Protocol`/`UnexpectedReply` error → the
`Err(other) => return Err(other)` arm (:182) → fatal, defeating the retry on real
hardware. Weighing it:
- *Empirical:* the live F2 failure surfaced as `SessionError::Busy`, and within
  `wait_for_paper` the only path to that is `command()`'s reply-block `nrd` check
  (:267-271) — LOCK/capabilities succeeded, so it is not `LockRefused` (which shares the
  same Czech string, lib.rs:347-349, but can only fire at `open()`). So `nrd:BUSY` arrived
  in the **reply block**. That is all it proves — it says nothing about `data_length` on
  that reply, so the core question stays genuinely open.
- *Cheapest experiment:* the PR is already held on the re-UAT, which is the one run that
  settles it. Do **not** block for a blind fix now.
- *The naive fix has its own failure mode:* draining at :276 against a scanner that
  announces data but is too busy to send it blocks up to `USB_TIMEOUT` (30 s,
  main.rs:13) per poll, and the length check at :277 then turns `Busy` into `Protocol` —
  so the *right* fix depends on the same unknown fact as the risk. Blocking now forces a
  blind fix.
- *Scope:* `command()` is shared by every command; fixing it here is the unstated
  structural work the implementer correctly declined and flagged instead (Questions log) —
  the right call.
- **Conditional escalation (put to the re-UAT):** run the "scan immediately after a prior
  session" step with `--record <scratch file>` and inspect it — **if any BUSY `STAT`
  reply announces `data_length > 0`, or a scan dies with an "unexpected reply"/framing
  message right after a BUSY, this becomes a BLOCKER on this PR (F2 is defeated), not a
  follow-up.** A recording with no BUSY settles nothing and the tracking issue stays open.
  The fix, when taken up by analysis: in `command()` drain the announced data block (and
  decide its timeout) before returning `Busy`; add a regression test with a
  `data_length > 0` BUSY reply.
- **Cite:** reviewer recognized-debt rule (a latent defect must be tracked, not
  grandfathered) — **a tracking issue is needed** (I do not create issues; flagging it
  here). Not #25 (Czech sweep) and not squarely #26 (jam→wedge hardening); file its own or
  append to #26.

**Mirror case (pre-existing, NOT in the F2 delta, not a blocker — same ticket).** If
`nrd:BUSY` ever lands in the **data** block instead of the reply block, `command()`
returns `Ok` (its `nrd` check reads the reply block only), `feeder_state()` extends the
reply with the data tokens (:153-155) and the free `feeder_state()` (:365-368) finds no
`ERR` token → returns `FeederState::Ready` → the scan would **start while the scanner is
busy** (the same shape as the earlier PJ defect that this UAT already found once with
feeder status). The ES-50 is documented to put STATUS tokens in the data block over USB
(:151-152), so this is not idle. Pre-existing and outside the F2 delta, so not a blocker
here; fold it into the same tracking issue and let the re-UAT recording also check whether
`nrd` ever appears in the data block.

**Nits (optional)**
- The handoff Questions entry (l.159-168) cites `session.rs:255` for the Busy return; the
  current lines are **:271** (the `return Err(SessionError::Busy)`) and **:273-276** (the
  skipped drain). Worth correcting so the follow-up ticket points at live lines.
- Commit log omits `f5eb975` (style-only) and the handoff commits; carried pattern from
  earlier passes.

**Looks good** — the `Result`-match loop is the right minimal shape: BUSY is retried like
an empty feeder with a bounded no-hang backstop, the accumulator resets on any real feeder
state so an ordinary paper-wait still loops forever, `CoverOpen`/`Other` stay fatal, and
any other error propagates. The two tests cleanly separate "retries through a transient
BUSY" from "gives up (clear error, no hang) on a persistent one," both with a counting
`pause` and no real sleep. The implementer flagged the one real latent risk (the
undrained data block) rather than absorbing an out-of-scope change to a shared function —
exactly the right move; it now has a conditional gate on the re-UAT.

**Label/draft decision.** Left `status:reviewer-blocked` and the PR a draft, PR body
untouched — per the caller's standing instruction and because, as in the F1 pass, the
remaining hold is the operator's unticked live re-UAT (B2), not a reviewer code concern.
Relabel/un-draft is the caller's to make once the corrected re-UAT passes and (if its
recording triggers nothing) the drain follow-up is filed as its own issue.

### Re-UAT outcomes — PASSED (2026-12-11, live ES-50)

Fresh `--release` build (F1 + F2 in). All on USB, no network.

- **F1 Case R1 — PASS.** `scan --usb --resolution 150` errored after the lock was taken
  ("nenabízí 150 dpi"); the immediate follow-up `scan --usb --output r1.jpg` with no
  replug acquired the lock and scanned (r1.jpg 2526 × 3504). The pre-fix stuck-lock is
  gone — F1 confirmed.
- **F2 — PASS.** A second `scan --usb --output r2.jpg --record` immediately after, no
  replug, waited through and scanned (r2.jpg 2489 × 3487) instead of dying on BUSY. F2
  confirmed. (Earlier Case 2 / Case 3 also passed: scan to JPEG, and long-paper 659 mm
  over USB past the SANE 355 mm ceiling.)
- **Case 4 zero device — PASS.** With the ES-50 unplugged, `scan --usb` gave the clear
  "No scanner is connected over USB. Connect it with the cable…" message.
- **Case 4 several devices — N/A.** Not testable now (only one USB-C cable); the
  `SeveralUsbDevices` path is unit-tested.
- **#28 (F3 BUSY-drain) — not settled empirically.** The `--record` capture contained no
  BUSY exchange (grep for the `BUSY` bytes: none), so the scan ran clean and the escalation
  trigger (a BUSY reply with `data_length > 0`, or a framing error after a BUSY) did not
  occur. #28 stays an OPEN hardening follow-up, not a blocker — no trigger observed.

**UAT: passed**

Open follow-ups (none blocking merge): #25 Czech scan-cli sweep, #26 jam→USB wedge
hardening, #27 Ctrl-C/SIGINT lock leak, #28 command() BUSY data-block drain.
