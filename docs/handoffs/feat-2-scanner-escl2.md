# Handoff: Phase 1: drive the Epson scanner over Wi-Fi with our own ESC/I-2 implementation (#2)

**Branch:** `feat/2-scanner-escl2`
**Issue:** #2 — https://github.com/zajdasoft/dato-receipt/issues/2
**Started:** 2026-11-20
**Status:** in-progress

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

- [ ] `crates/scanner-escl2`: message encoding/decoding with unit tests
- [ ] Capability parsing (ADF area, min, max, formats, JPEG quality range, auto scan, alignment)
- [ ] Scan session: start on insert (auto scan or polling), scan up to `AMAX`, JPEG stream, page end with real size
- [ ] Cut to page size and crop to the receipt
- [ ] TCP transport behind a transport trait; fake transport for tests
- [ ] `apps/scan-cli`: `capabilities` and `scan` (waits for paper, writes PNG/JPEG), `--record <file>`
- [ ] Remove `apps/box`; update `README.md`, `AGENTS.md` map and the Cargo workspace
- [ ] Test fixtures from a real exchange (captured in UAT with `--record`)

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
