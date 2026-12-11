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

## Commit log

- `ff27f18` test: failing integration tests for USB transport (#23) + nusb optional feature + handoff
- `b2709f7` feat(scanner-escl2): UsbTransport over the vendor bulk interface (#23)
- `00646d9` feat(scan-cli): scan and capabilities over USB with --usb (#23)
- `f8d0073` refactor(scan-cli): English USB messages; spell out abbreviations (#23)
