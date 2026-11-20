# Handoff: Phase 1: drive the Epson scanner over Wi-Fi with our own ESC/I-2 implementation (#2)

**Branch:** `feat/2-scanner-escl2`
**Issue:** #2 — https://github.com/zajdasoft/dato-receipt/issues/2
**Started:** 2026-11-20
**Status:** completed

## Scope (from issue body)

Phase 1 of `docs/design.md`: the phone will drive the scanner directly, so we need our own implementation of Epson's ESC/I-2 protocol in Rust, plus a small command-line tool that proves it on real hardware before any app exists.

- New crate `crates/scanner-escl2`: ESC/I-2 message encoding and decoding (pure, no I/O), and a scanner session over a transport trait with a TCP transport (Wi-Fi Direct / network). Capabilities are read from the scanner, never hard-coded.
- New binary `apps/scan-cli` (macOS and Linux): find the scanner at a given address, print its capabilities, wait for paper and scan on insert, save the receipt image.
- Behaviour, from the spike in `docs/spikes/2026-11-20-ds80w-network.md`:
  - request the scan length up to the scanner's `AMAX` (DS-80W: 215.9 × 1828.8 mm), not `AREA`;
  - JPEG transfer (the DS-80W offers JPEG only), quality chosen by us;
  - cut the image to the page size the scanner reports at page end (`pen`);
  - crop the receipt from the dark scanner background (receipt is left-aligned);
  - start on paper insert: use the scanner's "auto scan" capability if it does that, otherwise poll the feeder state.
- Retire the `apps/box` placeholder (no computer in the car).

Out of scope: USB transport, phone apps, extraction, ISDOC.

### Acceptance

1. `scan-cli capabilities <address>` against the DS-80W over Wi-Fi Direct prints area, min, max, formats and auto-scan support matching the spike.
2. `scan-cli scan <address>` waits with no paper, starts on its own when a receipt is inserted, and writes an image cut to the receipt: no dark background, no filled band below.
3. A paper strip longer than 355.6 mm scans complete.
4. An A4 sheet comes back at A4 height (no 6 cm overrun).
5. A crooked insert still produces a complete, readable image.
6. Tests pass without a scanner (fake transport); `cargo fmt --check` and `cargo clippy -D warnings` are clean.

To find out during UAT and record here (not blocking): whether the scanner can join another Wi-Fi network (home Wi-Fi, iPhone hotspot, the car's Wi-Fi) alongside or instead of Wi-Fi Direct; whether the scanner's Wi-Fi Direct or an iPhone hotspot coexists with wireless CarPlay.

## Notes from analysis

- **No scanner in the cloud session.** Acceptance 1–5 are verified by the operator in UAT on the DS-80W (Mac on the scanner's Wi-Fi Direct, scanner at `192.168.223.1`). The implementer proves behaviour with the fake transport and leaves hardware verification to UAT; do not claim hardware results from tests.
- **No recorded exchange exists yet.** Build the fixtures from the protocol behaviour as observed in the spike and described below. Give `scan-cli` a `--record <file>` option that writes the raw exchange, so the operator can capture a real one in UAT; those recordings then become test fixtures (strip anything that is not protocol bytes; never commit receipt images with card data).
- **SANE `epsonds` is GPL** (`backend/epsonds*.c` in gitlab.com/sane-project/backends). Read it to understand behaviour; do not copy or translate code (review rule R9). What the spike and a reading of it established:
  - Messages are text-tagged: a scan request is a sequence of `#`-prefixed four-letter tags with values, e.g. colour mode (`#COLM008` gray 8-bit), transfer format (`#FMTJPG` with `#JPGd090` quality), resolution (`#RSMd300#RSSd300`), buffer size (`#BSZi0262144` for the DS-80W family), scan area. Values are typed by a prefix: `d` + 3 decimal digits, `i` + 7 decimal digits.
  - Capabilities arrive as tokens; the ADF reports `AREA` (standard area), `AMIN`, `AMAX` (maximum, long paper) in hundredths of an inch, plus flags such as `ASCN` (auto scan), `PREF` (auto pre-feed), `ALGNLEFT`. The DS-80W reports area 850×1400, min 200×200, max 850×7200, formats `LISTJPG`, JPEG quality range `RANGd001d100`.
  - End of page comes as a `pen` token carrying the real width and height of the scanned page.
  - With no paper, starting a scan fails at once with the "out of documents" status (≈0.6 s), which makes polling cheap.
  - The JPEG header declares the requested height; the stream ends early at the paper end. Decode tolerantly and cut to the `pen` height.
  - Network transport: the scanner listens on TCP; check SANE's `epsonds-net.c` for the port and the framing header around each message.
- **Placement.** `scanner-escl2` holds protocol and session; image cutting and cropping can live there or in a small module of `scan-cli` — keep `receipt-core` untouched (R3). Transport behind a trait (R4). Limits come from capabilities, not constants (R9).
- **Crop.** The receipt is white on the scanner's dark background, left-aligned; threshold by contrast and take the bounding box of the paper.
- Parameters: `docs/workflow.md`. Review rules: `docs/review-rules.md` (R3, R4, R5, R7, R9 apply).

## Tasks

- [x] `crates/scanner-escl2`: message encoding/decoding with unit tests — `f30caa7`
- [x] Capability parsing (ADF area, min, max, formats, JPEG quality range, auto scan, alignment) — `58443e5`
- [x] Scan session: start on insert (auto scan or polling), scan up to `AMAX`, JPEG stream, page end with real size — `2a92476` (polling only; see Q1)
- [x] Cut to page size and crop to the receipt — `0114051`
- [x] TCP transport behind a transport trait; fake transport for tests — `ead030d`
- [x] `apps/scan-cli`: `capabilities` and `scan` (waits for paper, writes PNG/JPEG), `--record <file>` — `4f279ed`
- [x] Remove `apps/box`; update `README.md`, `AGENTS.md` map and the Cargo workspace — `672ea98`
- [ ] Test fixtures from a real exchange (captured in UAT with `--record`) — open by design (2026-11-20): needs the DS-80W. `--record` and `ScriptedTransport::from_recording` are in place; a capture becomes a fixture by replacing the image bytes in the `IMG` data lines and adding a replay test next to `crates/scanner-escl2/tests/recording.rs`.
- [x] (added by implementer 2026-11-20) Integration tests for acceptance 1–6, committed failing — `3cce1fc`

## Questions

(implementer appends `Q (date): …`; analysis answers `A: …` in place)

- Q1 (2026-11-20): How is "auto scan" (`ADFASCN`) started in ESC/I-2? Neither the spike nor the reference backend's behaviour shows a request that turns it on, so nothing was invented. The session always polls `STAT` every 500 ms until the feeder stops reporting `ERR ADF PE`; `ASCN` is only read and printed. UAT: does polling start on insert reliably? If an auto-scan request turns up, it is a follow-up.
- Q2 (2026-11-20): Gamma. By default the scan sends `#GMMUG18` (`ScanSettings::gamma`), as the reference backend does for scanners without a hardware lookup table. No token we read says whether the DS-80W has one. UAT: is the gray image well exposed? If it is too light, `gamma: None` is the switch.
- Q3 (2026-11-20): The transfer chunk size `#BSZi0262144` is our own setting (`ScanSettings::transfer_buffer_size`), not a scanner limit: no capability token reports it. 262144 is the value seen to work for the DS-80W family.
- Q4 (2026-11-20): `scan-cli` texts are in Czech (R6), although it is an operator tool. Say if the CLI should be in English.

## Commit log

- `3cce1fc` test(scanner-escl2): integration tests for #2 (all failing)
- `f30caa7` feat(scanner-escl2): encode requests and decode replies and tokens
- `58443e5` feat(scanner-escl2): read capabilities from INFO and CAPA tokens
- `ead030d` feat(scanner-escl2): transport trait, TCP transport, recording and fake scanner
- `2a92476` feat(scanner-escl2): scan session with feeder polling and AMAX-length JPEG scan
- `0114051` feat(scanner-escl2): decode the page, cut it to pen, crop the receipt
- `4f279ed` feat(scan-cli): capabilities and scan commands with --record
- `672ea98` chore: retire apps/box, map scanner-escl2 and scan-cli

## Notes back to analysis

- **Verification (2026-11-20, cloud, no scanner):** `cargo test --workspace` passes all 65 tests. `cargo fmt --all --check` and `cargo clippy --workspace --all-targets -- -D warnings` are clean. The binary was also run against a throwaway TCP emulator of the frame protocol (not committed). `capabilities` printed the DS-80W values, the recording was written, and an unreachable address gave the kind Czech message. No hardware result is claimed; acceptance 1–5 are for UAT.
- **Protocol as implemented (from observed behaviour, R9):** TCP port 1865. Every message travels in a 12-byte `IS` frame (kind, header length 12, payload length). Passthrough frames carry an 8-byte data header (request length, expected reply length). After the welcome frame a lock frame (`0x2100`) is sent and the scanner answers ACK; an unlock frame (`0x2101`) is sent on drop. ESC/I-2 sequence: `FS X` lock, `INFO`, `CAPA`, `STAT`, `PARA`, `TRDT`, an `IMG ` loop until `pen`, then `FIN `.
- **Scan request:** `#ADF#COLM008#FMTJPG #JPGd<quality>#GMMUG18#RSM…#RSS…#BSZi0262144#ACQi0000000i0000000i<AMAX width px>i<AMAX height px>`, e.g. 2550 × 21600 px at 300 dpi. Resolution, quality, JPEG and 8-bit gray are checked against the capabilities before waiting for paper.
- **Crop:** Otsu threshold, then 4-connected bright regions. Specks smaller than 1/50 of the largest region are dropped, and the image is cut to the bounding box of the rest. A crooked sheet keeps its corners: dark triangles stay at the corners, since deskew is not in scope.
- **Debt / follow-ups:** `docs/workflow.md` BUILD_COMMANDS still names the `receipt-box` cross-build. That file holds project-owned parameters, so it is left for analysis to edit. The `crates/receipt-core/src/lib.rs` doc comment still mentions "the scanner box"; it was left untouched (R3 trigger, out of scope). The CLI sends `FIN` after its single scan. Scanning several receipts in one session may need `FIN` + lock + `RESA` between pages, as the reference backend does for ADF scanners. Phase 1's one-shot CLI does not need that.
- **Memory:** before the cut, a full `AMAX` page decodes to 5100 × 43200 gray at 600 dpi (≈220 MB), or ≈55 MB at 300 dpi. That is fine on a Mac and worth knowing for the phone apps.
- **Checkpoint after the integration tests** was not held interactively because this ran as a subagent. The tests are in commit `3cce1fc` for review.
- **For UAT:** run every case with `--record exchange.txt`. The recordings contain receipt image bytes; replace the `IMG` data lines before committing any of them (card data).

## Review

(reviewer appends a dated entry per run)

## Review (2026-11-20) — head `350dbec`

**Verdict: clean pass.** No blockers, no open security finding. Hardware acceptance (1–5) still has to be checked in UAT. Nothing here claims a hardware result.

**Gate (B2).** Status is `completed`. Ticked Tasks match commits: `f30caa7` messages, `58443e5` capabilities, `ead030d` transport/fake/recording, `2a92476` session, `0114051` cut/crop, `4f279ed` scan-cli, `672ea98` box retired, `3cce1fc` integration tests. The test edits inside `f30caa7` are only rustfmt reflow; the assertions match `3cce1fc` exactly, so no test was weakened. Handoff Scope matches the issue #2 Scope. Task 8 (fixtures from a real exchange) is open by design because it needs the DS-80W. `--record` and `ScriptedTransport::from_recording` are in place. Acceptance 6 does not depend on Task 8, so it is not a blocker. It has to be closed in UAT or moved to a follow-up ticket before merge (operator decides).

**B1 — pass.** `cargo test --workspace`: 65 passed, 0 failed. Integration tests cover acceptance 1–6 against the fake transport (`tests/scan.rs`, `tests/capabilities.rs`, `tests/network.rs`, `tests/recording.rs`, `apps/scan-cli/tests/commands.rs`). The full suite ran because the diff touches `Cargo.toml`/`Cargo.lock` (FOUNDATIONAL_PATHS).
**B3 — pass.** No credentials, keys or `.env` files in the diff.
**B4 — pass.** One branch, one PR (#3), and `main` has no direct commits for this ticket.
**R3 — pass.** `crates/receipt-core` is untouched.
**R4 — pass.** All scanner I/O goes through the `Transport` trait. `NetworkTransport` is generic over `Read + Write`, and the network tests use an in-memory stream. No test reaches a real scanner or network.
**R5 — pass.** `cargo fmt --all --check` is clean. `cargo clippy --workspace --all-targets -- -D warnings` is clean (exit 0, re-run after touching sources). No `unwrap`/`expect` outside tests. No abbreviated identifiers found.
**R6 — pass (CLI texts Czech, kind, say what to do; test asserts no "chyba"/"error").**
**R9 copying — pass.** Compared against SANE `epsonds-net.c`, `epsonds-cmd.c` and `epsonds.c`. The shared items are wire-protocol facts: port 1865, the `IS` frame and 8-byte data header, lock/unlock kinds `0x2100`/`0x2101` with the 7-byte lock payload, the four-letter command codes, the `#`-token value typing, and the `PARA` tag order. These are expected. Nothing copies SANE's structure. SANE uses callback parsing (`esci2_parse_block` + `*_cb`), `netbuf` buffering and `sprintf`/`strcat` assembly. This crate builds typed `Token`/`Reply`/`Capabilities` values, uses a generic `h`-length binary value instead of SANE's `GMT` special case, and returns `Result` errors. No SANE comments, debug strings or identifiers were found (grep for `passthru`, `data offset`, `esci2`, `epsonds`, `netbuf`). The new dependencies carry no GPL license (`cargo metadata`).
**R9 limits — pass.** Area comes from `AMAX` (falling back to `AREA`). Resolution, JPEG quality, JPEG format and 8-bit gray are each checked against `CAPA` before waiting for paper. `#BSZi0262144` is acceptable. It is a transfer-chunk setting we send, no capability token reports it, it can be configured in `ScanSettings::transfer_buffer_size`, and it is the conservative value known for the DS-80W family. Gamma `UG18` is acceptable. It is an image-tone choice, not a scanner limit, and `gamma: None` turns it off (Q2). `JPEG_DIMENSION_LIMIT` is a JPEG format limit, not a scanner limit.

**Should fix**
- R7: the PR description's Evidence links only the spike and shows no result from this implementation. Before merge, add the UAT result: `scan-cli capabilities` output, a scan run log, and a redacted receipt image. Paste the emulator run output now if it helps.
- B2: `3cce1fc` adds `[profile.dev.package."*"] opt-level = 2` to the root `Cargo.toml`, a FOUNDATIONAL path that no Task describes. It supports test speed and is harmless, but it should be recorded in this handoff's Notes.
- Debt with no ticket: `docs/workflow.md` BUILD_COMMANDS still names the deleted `receipt-box` cross-build, and its PROJECT_NOTES mention "the box". The `crates/receipt-core/src/lib.rs` doc comment says "the scanner box". Both files belong to cowork or are out of scope here, so cowork should file or fix them (implementer flagged this already).

**Nits**
- R6: some failure messages put the English `Display` of the inner error in parentheses, e.g. `({other})`, `({problem})` in `apps/scan-cli/src/lib.rs` `describe_failure`. An I/O detail such as "os error 111" can then reach the Czech text. Acceptable for an operator tool (see Q4).

**For UAT (watchpoints)**
- `NetworkTransport::exchange` reads exactly one frame per reply. If the DS-80W splits a 256 KiB `IMG` chunk across frames, the session reports a "data bytes instead of the announced" protocol failure. `--record` will show it.
- `wait_for_paper` polls with no upper bound while the scanner is locked. Check whether the scanner drops the lock or the connection during a long wait (the lock payload may carry a timeout).
- Q1: polling `STAT` for `ADF PE` instead of auto scan. Q2: exposure with `UG18`. The reference backend also uploads a tone table for scanners without a hardware lookup table, and this implementation does not, so judge exposure on the image.

## UAT

(after review)
