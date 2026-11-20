# Handoff: scan-cli wifi-setup — join the DS-80W to a Wi-Fi network from our own code (#7)

**Branch:** `feat/7-wifi-setup` (worktree off `origin/main`)
**Issue:** #7 — https://github.com/zajdasoft/dato-receipt/issues/7
**Pull request:** #8 (draft) — https://github.com/zajdasoft/dato-receipt/pull/8 (depends on #6)
**Started:** 2026-11-20
**Status:** completed — awaiting review, then UAT

> **Rule change (operator, 2026-11-20):** user-facing strings are **English in
> code**; localization lives in a separate layer, not inline. This reverses the
> old `docs/workflow.md` / review-rules R6 ("user-facing text is Czech"). This
> PR's new `wifi-setup` strings are English. Pre-existing Czech strings
> (`describe_failure`, `describe_scan`, capabilities output in `apps/scan-cli`,
> and the box/app text) are **not** converted here — follow-ups below. The
> reviewer should read #7's English as intended, not an R6 violation.
>
> **UAT progress (2026-11-20, live):** scanner reachable on DIRECT-, MAC read
> (`<MAC>`); the full cableless flow ran live for an open throwaway SSID
> (unlock accepted, write accepted/staged, commit sent); `--dry-run` for the real
> `Zajdasoft_sklad` WPA2 target produced correct bytes (SSID literal, `04` WPA2,
> 16-byte passphrase masked). The final live leave+join was **deferred** — it
> kept dropping the operator's production deploy (DIRECT- has no internet, macOS
> roams off). Finish when DIRECT- can be held. The earlier (pre-#7) session
> already proved an end-to-end join of a real hotspot.

## Follow-ups (operator to confirm)

- Record the English-strings rule in `docs/workflow.md` (PROJECT_NOTES) and
  review-rules R6; decide the localization layer.
- Sweep the remaining Czech strings in `apps/scan-cli` (`describe_failure`,
  `describe_scan`, capabilities output) to English.
- Localization mechanism (so strings are not hardcoded English).
- Read the WPA2 passphrase from the macOS Keychain in the tool itself
  (`security find-generic-password -wa <SSID>`, as Epson's installer does), so it
  need not be entered by hand.
- USB transport for provisioning (avoids the Wi-Fi Direct roaming problem).

## Scope (from the issue)

A `scan-cli wifi-setup --ssid <name> [--open|--wpa2]` subcommand that joins the
Epson DS-80W to a station-mode network over the scanner's Wi-Fi Direct AP, using
the proven plaintext cableless ENPC flow (UDP 3289) — no Epson installer, no
cryptography. The WPA2 passphrase comes from an interactive no-echo prompt and is
never a CLI argument, never logged, never written to disk.

SPEC: `docs/ds80w-enpc-protocol.md` (landed in PR #6 — not in this branch's tree
yet; read it on the #6 branch or at `scratch/scanner-wifi/results/path-a-wire-format.md`
+ `scratch/scanner-wifi/HANDOFF.md`, which hold the end-to-end success record).

## The proven flow (ground truth — `cless_write.py` joined the hotspot live)

Host on `DIRECT-…`, scanner `192.168.223.1`, ENPC UDP 3289. ENPC frame:
`"EPSON"(5) | type(1) | devtype(1) | devnum(1)=0 | function(2 BE) | result(2 BE) | length(2 BE) | payload`.

1. `Q 07/0x0000` → reply `result=0x0000`, **payload[0..6] = scanner MAC** (read
   it here; doubles as the reachability check). Live reply payload began
   `<MAC> …`.
2. `S 00/0x0100` unlock — payload `MAC(6) | 0xf0 | 0x00 0x3c` → `result=0x2000`.
3. `C 07/0x0010` write — payload
   `0x01 (STAMode) | 0x0b (Channel) | SSID(32, zero-padded) | SecurityMode(1) |
   [1-byte len][ASCII passphrase]`; SecurityMode `0x00` open / `0x04` WPA2-PSK;
   passphrase omitted when open → `result=0x0000` (staged).
4. `S 00/0x0100` lock/commit — payload `MAC(6) | 0x01 | 0x00 0x3c` → `result=0x2000`.
   Scanner applies the staged config, restarts its radio, leaves `DIRECT-`. No
   reboot packet.

**The write payload does NOT start with the MAC** — only the devtype-00 0x0100
unlock/lock carry it. (The doc's general "every set/command payload begins with
the MAC" does not hold for the devtype-07 cableless write; the live success record
and `cless_write.py` build_write both omit it.)

Rules: UDP replies are flaky → retry each send until its result code comes back;
**match the reply's type (lower-cased) / devtype / function** so a late reply to a
retry is not counted as the next step's confirmation; confirm the write
(`0x0000`) **before** the lock; `0xffff` = definite refusal (stop, do not lock); a
**lost lock reply is not failure** (if the commit took, the scanner has already
left and every retry times out — fall through to the DIRECT- poll). All packets
inside the 60 s LockTimeout.

### Deviations from the original brief (per the landed doc)

- No `CablelessSetupProbe`, no reboot packet (`Q 07/0x0000` is the reachability +
  MAC source; unlock → write → lock is the whole sequence).
- No `Q 0x0094` read-back: `07/0x0010` is write-only and a good commit makes the
  scanner leave `DIRECT-`. Success in the tool = the reachability poll stops
  answering; the join is confirmed in UAT.

## Design

- `apps/scan-cli/src/enpc.rs` — pure ENPC frame encode/parse + the cableless
  payload builders. Unit-tested against fixtures with a **fake MAC/SSID** (never
  the real scanner MAC or the operator's hotspot name). Apostrophe asserted to
  go out as byte `0x27`.
- `apps/scan-cli/src/wifi_setup.rs` — the flow behind a `Datagram` seam trait
  (R4): one send / one reply, `Ok(None)` on timeout; the flow does the retry,
  reply matching and step logic. `UdpDatagram` wraps `UdpSocket`; tests use a fake.
  `Passphrase` is its own type with **no `Debug`/`Display`**, validated 8–63
  printable ASCII, never placed in an error variant. `Security::{Open, Wpa2}`.
  English progress + error text (operator rule, 2026-11-20).
- `main.rs` routes `wifi-setup` to the UDP path (NOT the TCP scan session); the
  no-echo prompt (`rpassword`) lives in the binary, so `run_wifi_setup` takes an
  already-built `Security` and tests need no TTY.
- `--record` is **refused** for `wifi-setup` (the write packet carries the
  passphrase; refusing guarantees it never reaches disk).

Placement note: ENPC lives inside `scan-cli` for this ticket (one subcommand, UDP
only). Extract to `crates/scanner-enpc` if the deferred USB path or app-side
provisioning later needs the same frames.

## Tasks

- [x] `enpc.rs`: frame encode/parse + payload builders, unit tests (fake MAC/SSID,
      apostrophe 0x27, SSID 32 zero-pad, 1-byte password prefix, secmode bytes)
- [x] `wifi_setup.rs`: `Datagram` trait + `UdpDatagram`; `Passphrase`/`Security`;
      `run_wifi_setup` (reachability+MAC → unlock → write → commit → DIRECT- poll)
- [x] Integration test `tests/wifi_setup.rs`: stateful fake scanner — asserts the
      exact packet sequence, retry on dropped reply, abort-before-commit on refusal,
      DidNotLeave when the scanner stays, NotReachable when silent, passphrase never
      in the progress text
- [x] `main.rs`/`lib.rs`: subcommand, SSID validation (non-empty, ≤32 bytes),
      WPA2 8–63 ASCII, passphrase through an **injectable reader**
      (`resolve_security`, no-echo `rpassword` in the binary, a fake in tests),
      `--record` refused in the library (`check_record_allowed`), English
      `describe` for the new errors
- [x] `cargo fmt --check`, `cargo clippy -D warnings`, full `cargo test --workspace`
      (91 pass; `rpassword` added libc + rtoolbox to `Cargo.lock`, a
      FOUNDATIONAL_PATH — whole suite run)

## Acceptance (issue)

1. `wifi-setup --ssid <name> --open|--wpa2` builds the exact proven ENPC sequence
   and, in UAT on the DS-80W, joins the scanner (tool reports it left DIRECT-).
2. Passphrase from the prompt only — never an argument, printed, recorded or committed.
3. SSID goes out as literal UTF-8 (real apostrophe) — unit-proven.
4. Tests pass with no scanner/network (fake datagram); fmt + clippy clean.

## UAT (operator-gated, live write to real hardware)

Verified by the operator on the DS-80W, Mac joined to the scanner's `DIRECT-` AP.
No live write runs from the build session; the live run is the UAT itself, and
the exact bytes are shown to the operator before any live packet. Steps: `--open`
throwaway SSID first (harmless if wrong), then the real `--wpa2` hotspot join;
success = scanner leaves DIRECT- and appears on the target network (Epson
DocumentScan finds it). The operator runs `wifi-setup` from a terminal (the
passphrase prompt needs a TTY).
Note: iOS Personal Hotspot isolates client↔client — a box as a second hotspot
client cannot reach the scanner; the phone's own apps can.

## Open / notes

- SecurityMode `0x04` (WPA2-PSK) and `0x00` (open) are live-confirmed; WEP/mixed
  are out of scope (read the scanner's own stored byte if ever needed).
- Password framing `[1-byte len][ASCII]` is live-confirmed.

## Review (2026-11-20)

**Verdict: BLOCKED** (two blockers — B2 below, and a B1 raised in the Addendum at
the end of this entry). PR #8 left a draft; UAT with the operator is live and the
operator un-drafts after it. Round 1.

### Gate
- Handoff `Status: completed` ✓. Worktree clean at review time (HEAD `5f74410`).
- Issue #7 Scope (explicit In/Out of scope) and Acceptance cover only the
  `wifi-setup` subcommand. The feat commit `b4805be` is in scope and faithful to
  that contract. The handoff Tasks are all ticked, but carry no commit hashes.
- Commit `109e9b5` does work no Task describes (see B2).

### Core rules
- **B1** — `cargo test --workspace`: **85 passed** (13 suites); `cargo fmt --all
  --check` clean; `cargo clippy --workspace --all-targets -D warnings` clean. Full
  suite run because the diff touches FOUNDATIONAL_PATHS (`crates/receipt-core`,
  `Cargo.lock`). One acceptance-criterion coverage gap — see Should-fix 3.
- **B2** — **BLOCKER.** Commit `109e9b5` is unstated scope (details below).
- **B3** — clean. No committed credentials/tokens/keys. (The real scanner MAC
  appears in the handoff — not a secret, see Should-fix 1.)
- **B4** — clean. One branch (`feat/7-wifi-setup`), one PR (#8), based on `main`
  (not stacked on #6), no commits on the default branch.

### Project rules (docs/review-rules.md)
- **R1 / R2 / R8** — not triggered (no receipt lifecycle, journal, upload queue
  or confirmation change).
- **R3** — triggered (`crates/receipt-core/src/lib.rs` touched); passes — the
  change is a doc-comment wording only, no hardware/network/filesystem/platform
  dependency. (The touch itself is part of the B2 scope-creep commit.)
- **R4** — pass. The ENPC flow runs behind the `Datagram` seam trait; `UdpDatagram`
  is the real transport, a stateful `FakeScanner` drives the suite — no real
  scanner or socket in tests.
- **R5** — pass on the hard checks: no `unwrap`/`expect` outside tests
  (`unwrap_or` only, no panic), fmt and clippy clean. Abbreviation nit below.
- **R6** — Czech user-facing text; `describe_failure` / `describe_wifi_setup` say
  no "chyba"/"error". One interpolation caveat — see Should-fix 4.
- **R7** — pass. PR body `## Evidence (R7)` shows the test run, `--help`, and a
  live demonstration of the `--record` refusal (Czech message).
- **R9** — not triggered (`crates/scanner-escl2` untouched). The ENPC code lives
  in `scan-cli`, written from observed behaviour / our own RE record, not SANE.

### Focus checks
- **(a) ENPC framing + 07/0x0010 layout vs spec + ground truth** — correct. The
  14-byte header (`encode`/`parse`) matches the spec byte-for-byte. The cableless
  write omits the MAC and lays out `STAMode|Channel=0x0b|SSID(32 zero-pad)|
  SecurityMode|[1-byte len][ASCII]`; unlock/commit carry `MAC|mode|timeout(0x003c)`.
  Verified byte-for-byte against the ground-truth `scratch/scanner-wifi/cless_write.py`
  (`build_write` omits the MAC; `build_unlock` prepends it) — a match. The spec
  doc's general sentence "every set/command payload begins with the MAC" is
  over-broad for devtype-07; the implementer correctly flagged this in the handoff
  (see Should-fix 2 for the doc). Lock window: unlock→write→commit is well inside
  the 60 s LockTimeout.
- **(b) password handling** — strong. Prompt-only (`rpassword`, no echo); no
  passphrase CLI argument exists; `Passphrase` has no `Debug`/`Display`, never
  enters an error variant, never in progress text, masked in `--dry-run`;
  `--record` refused for `wifi-setup` (and the UDP path never routes through the
  recording transport anyway). No passphrase in the diff.
- **(c) typed errors / Czech / 2-space / no abbreviations** — thiserror typed
  errors throughout; no panics outside tests; 2-space, edition 2024. Minor
  abbreviation + R6 interpolation items below.
- **(d) ENPC framing unit-tested against fakes** — yes. `enpc.rs` unit tests cover
  frame encode/parse, SSID 32 zero-pad, apostrophe `0x27`, 1-byte password prefix,
  security bytes; `tests/wifi_setup.rs` asserts the exact packet sequence,
  retry-on-drop, abort-before-commit on refusal, DidNotLeave, NotReachable, and
  passphrase-not-in-progress — all against a stateful fake, no real scanner/socket.

### Blockers (must fix before merge)
- **B2 — unstated scope in commit `109e9b5` ("docs(design): desktop tray apps and
  scanner network setup").** No Task in the handoff and nothing in issue #7's Scope
  describes this commit. It touches `docs/design.md` (new "Desktop apps" bullet,
  "Scanner network setup", a new "Phase 4b: desktop apps"), `AGENTS.md` (+`apps/desktop`),
  `README.md` (+`apps/desktop` row), `crates/receipt-core/src/lib.rs` (doc comment
  "scanner box" → "desktop"), and **the parameter file `docs/workflow.md`**
  (BUILD_COMMANDS: drops the `receipt-box` cross-build, substitutes `scan-cli`).
  This is design/analysis work — a new planned component and a config-parameter
  change — folded into an implementation PR, and it touches a FOUNDATIONAL_PATH.
  *Fix:* lift `109e9b5` out of PR #8 into its own docs/analysis change (its own
  ticket, or operator sign-off), and keep #8 to the #7 contract (`b4805be` + the
  handoff). *Cite: B2.*

### Should fix (not blockers but real)
1. **Real scanner MAC committed in the handoff** — the real scanner MAC appears
   literally at handoff line 28 and in the Design section (not re-quoted here, to
   avoid another committed copy). The protocol doc's own policy forbids it
   ("No ... MAC address or scanner-specific identifier appears in this file",
   issue #4 acceptance #3). Not B3 (the MAC is readable unauthenticated via
   `Q 07/0x0000` on DIRECT-), but scrub it to the fake MAC used in the tests.
   *Cite: issue #4 acceptance #3 / protocol-doc header.*
2. **Write step accepts any OK code, not strictly `0x0000`.** `send_until` for the
   `07/0x0010` write uses `is_accepted()` (`0x0000`|`0xe000`|`0x2000`), but the
   proven flow (issue #7 Protocol step 3; `cless_write.py` waits for `0x0000`
   before locking) confirms the staged write on `0x0000` specifically. Require
   `RESULT_STAGED` for the write so a commit never fires on an ambiguous OK reply.
   *Cite: focus (a) / ground-truth flow.*
3. **No test for the `--record` refusal** (acceptance #2, "never written to a
   recording"). The refusal lives in `main.rs::run` (binary, untested). Mitigated
   because `wifi-setup` never routes through `RecordingTransport`, but the invariant
   is security-relevant — move the refusal into the library and cover it. *Cite: B1
   / acceptance #2.*
4. **R6 interpolated `io::Error`.** `describe_wifi_setup` embeds `{problem}` for
   `Datagram`/`Prompt`/`Progress`; a std `io::Error` renders English like
   "…(os error 51)" inside an otherwise-Czech message, and can contain "error".
   The `failures_say_what_to_do_and_never_error` test covers no `WifiSetup` variant.
   Pre-existing pattern (`Image`/`Save` do the same) — track with a ticket rather
   than block. *Cite: R6.*
5. **`masked()` can leave a trailing passphrase byte visible** (`wifi_setup.rs:393`).
   It hex-substring-replaces over the whole frame; a passphrase whose hex coincides
   with the preceding length byte (e.g. 49×`'1'` → length `0x31`, hex `"31"`×50)
   masks the length byte plus the first 48 bytes and prints the last. Mask by offset
   (the passphrase starts at frame byte 50). Dry-run only and operator-facing, but
   it is the "never printed" invariant. *Cite: acceptance #2 / focus (b).*

### Nits (optional)
- **R5 abbreviations** against the closed allow-list in `workflow.md`
  (id,url,vat,ocr,pdf,api,usb,crn): `mac` (the spec's "hardware address"),
  `secret_hex` (the file elsewhere spells `hexadecimal`), and the acronyms
  `ssid`/`udp`/`enpc`/`wpa2`. The codebase already uses `jpeg`/`escl2`; propose
  extending the allow-list rather than renaming. *Cite: R5.*

### Looks good
Faithful, well-tested implementation of the proven cableless flow: framing matches
the spec and the live RE record byte-for-byte, the passphrase is handled with real
care (own type, no `Debug`/`Display`, masked, prompt-only, `--record` refused), and
the `Datagram` seam lets a stateful fake assert the exact packet sequence, the UDP
retry/reply-matching, and every abort path with no hardware in the suite. Neither
blocker (see the addendum) touches the wire format — the live UAT in progress
stays valid.

### Addendum (same round)

Two corrections to the entry above, still round 1, verdict unchanged (BLOCKED):

- **Second blocker — B1.** Should-fix 3 is upgraded to a blocker. Issue #7 Task 4
  asked for the no-echo prompt "through an **injectable reader**" — a testable
  seam. The implementation instead calls `rpassword::prompt_password` directly in
  `main.rs::run_wifi_setup_command` (binary, untestable), and the `--record`
  refusal sits beside it at `main.rs:35`, also untested. Acceptance #2 ("the
  passphrase is read from a prompt only — never a CLI argument, never written to a
  recording or any committed file") therefore has no test for its "never a CLI
  argument" and "never recorded" clauses. The risk is low (the UDP path never
  routes through `RecordingTransport`, and clap defines no passphrase argument),
  but B1 is about coverage of the acceptance criteria, not residual risk. *Fix:*
  move the reader and the `--record` refusal into the library and cover (a) the
  refusal, (b) the required mutually-exclusive `--open|--wpa2` group, and (c) that
  a `--password <x>`-style argument fails to parse. *Cite: B1 / acceptance #2.*
  So the verdict carries **two** blockers (B2 above, and this B1).
- **Gate — issue↔handoff drift.** The handoff's ticked Task 4 rewrote the issue's
  "injectable reader" as "no-echo prompt (`rpassword`)", which masks the dropped
  testable-seam requirement. Surfaced per the gate.
- **Gate — no commit hashes on Tasks.** The handoff Tasks are all ticked `[x]` but
  none carries a commit hash, so the ticked-Task→commit mapping had to be
  reconstructed from the log (`b4805be` = the feature; `109e9b5` = the
  out-of-scope docs commit, B2; `5f74410` = the status update). Add hashes.
- **Scope-creep commit authorship.** `109e9b5` was authored by the implementing
  agent (`Claude <noreply@anthropic.com>`), not the operator — so lifting it out
  of PR #8 is implementer rework, not an operator decision.

## Implementer response (round 1 — 2026-11-20)

Commits `dd2bc80` (English strings), then the fixes below in a follow-up commit.

- **B2 — not a defect in PR #8.** `109e9b5` is **already on `origin/main`**, not in
  this PR. Verified: `git log origin/main..HEAD` lists only `b4805be`, `5f74410`,
  the two reviewer-ledger commits and `dd2bc80`; `gh pr view 8 --json files` lists
  only `apps/scan-cli/**`, `Cargo.lock` and this handoff — no `docs/design.md`,
  `AGENTS.md`, `README.md`, `crates/receipt-core` or `docs/workflow.md`. The MAC
  the review saw via `apps/desktop` in the tree came from that pre-existing main
  commit, which this branch inherits as an ancestor. **No action in #8**; if
  `109e9b5` itself is unwanted on main, that is a separate concern on main.
- **B1 — fixed.** The passphrase reader is now an injected seam:
  `wifi_setup::resolve_security(wpa2, read_passphrase)` (binary passes
  `rpassword`, tests pass a fake); the `--record` refusal moved into the library
  as `check_record_allowed`. New tests: `resolve_security` open-skips-reader /
  wpa2-reads-and-validates / reader-error→Prompt; `record_is_refused_only_for_wifi_setup`;
  and clap tests `wifi_setup_requires_exactly_one_of_open_or_wpa2` and
  `wifi_setup_has_no_passphrase_argument`. `main.rs` has no untested logic left.
- **Should-fix 2 — fixed.** The write now confirms on `0x0000` specifically
  (`Accept::Staged`); unlock/commit/reachability keep `Accept::AnyOk`.
- **Should-fix 5 — fixed.** `masked()` masks the passphrase by offset (its
  trailing bytes), not by hex-substring; covered by
  `masking_covers_a_passphrase_whose_hex_matches_a_preceding_field`.
- **Should-fix 1 — fixed.** The real scanner MAC is scrubbed to `<MAC>` here.
- **Should-fix 4 — resolved by the rule change.** User-facing strings are now
  English (operator rule, see the top of this handoff), so there is no
  Czech/English mix; the interpolated `io::Error` is in an English message.
- **Nits (R5 abbreviations `mac`/`ssid`/`udp`/`enpc`/`wpa2`).** Left as-is —
  proposed as an allow-list extension in `docs/workflow.md` (a parameter file,
  operator-owned); tracked as a follow-up, not changed in this PR.

Full suite green after the fixes: `cargo test --workspace` 91 passed, `fmt` and
`clippy -D warnings` clean.

## Task → commit map

- `enpc.rs`, `wifi_setup.rs`, `main.rs`/`lib.rs`, integration tests, build —
  feature `b4805be`; English strings `dd2bc80`; reviewer fixes (B1, SF2, SF5, MAC
  scrub, response) in the follow-up commit this section is committed with.
- Status/PR link `5f74410`. Reviewer ledger `737571d`, `227d6a7`.

## Review (2026-11-20, round 2)

**Verdict: CLEAN PASS — no blockers, no open security finding.** Re-review of the
rework (branch tip `2eeb3b9`) against round 1. PR #8 **stays a draft** — a live
hardware UAT with the operator is still pending and the operator un-drafts and
merges (merge #6 before #8). Label moved `status:reviewer-blocked` →
`status:ready-for-uat`. Focused on confirming round 1's items landed; not a
re-derivation.

### Round-1 blockers — both cleared
- **B1 (injectable reader + acceptance-#2 coverage) — RESOLVED.** The passphrase
  now comes through an injected seam `wifi_setup::resolve_security(wpa2,
  read_passphrase: impl FnOnce() -> io::Result<String>)`; the binary passes
  `rpassword::prompt_password`, tests pass a fake. The `--record` refusal moved
  into the library as `lib.rs::check_record_allowed` and is called from
  `main.rs::run`. `main.rs` carries no untested logic. Tests added and green:
  `open_mode_builds_without_calling_the_reader`,
  `wpa2_mode_reads_and_validates_the_passphrase_through_the_reader` (incl.
  reader-error → `Prompt`), `record_is_refused_only_for_wifi_setup`, and the clap
  tests `wifi_setup_requires_exactly_one_of_open_or_wpa2` and
  `wifi_setup_has_no_passphrase_argument` (proves no `--password` argument exists).
  *Cite: B1 / acceptance #2.*
- **B2 (scope creep via `109e9b5`) — DISMISSED as a false positive.** Confirmed by
  the hub: `109e9b5` is already an ancestor on `origin/main`, not introduced by
  this PR. The PR delta `origin/main...feat/7-wifi-setup` touches only
  `Cargo.lock`, `apps/scan-cli/Cargo.toml`, `apps/scan-cli/src/{enpc,lib,main,wifi_setup}.rs`,
  `apps/scan-cli/tests/{commands,wifi_setup}.rs` and this handoff — no
  `docs/design.md`, `docs/workflow.md`, `AGENTS.md`, `README.md` or
  `crates/receipt-core`. The design/workflow changes round 1 saw are inherited
  from main. No action in #8.

### Round-1 should-fix / gate items — verified
- **SF2 (write confirms on `0x0000` only) — FIXED.** `send_until` for the
  `07/0x0010` write uses `Accept::Staged`, which confirms only on
  `result == RESULT_STAGED` (`0x0000`); unlock/commit/reachability use
  `Accept::AnyOk`. A non-staged OK reply (`0x2000`/`0xe000`) no longer triggers a
  commit — it retries to `Silent` → `NoReply`, no commit fires. *Cite: focus (a).*
- **SF5 (`masked()` offset masking) — FIXED.** `masked()` now masks the trailing
  `secret.len()` bytes by offset. Confirmed `enpc::write_wireless` appends
  `[length][passphrase]` as the final payload bytes, so the passphrase is exactly
  the frame tail; the length byte (not secret) stays visible. Covered by
  `masking_covers_a_passphrase_whose_hex_matches_a_preceding_field`. *Cite:
  acceptance #2 / focus (b).*
- **SF1 (real MAC scrubbed) — FIXED.** The handoff now carries only the `<MAC>`
  placeholder (×3). Scanned the whole current tree for the real MAC (colon and
  no-separator forms, extracted from history without quoting it): not found in the
  handoff, source, tests or fixtures. It survives only in the branch's git history
  (`b4805be`) — relevant only if #8 lands without a squash; non-blocking. *Cite:
  issue #4 acceptance #3.*
- **SF4 / R6 (interpolated `io::Error`) — moot under the operator's rule #1
  ("all source code is English"); `scan-cli` is the developer CLI, not the
  box/app runtime, so its English strings are correct, not an R6 violation.** The
  interpolated `io::Error` now sits inside an English message. *Cite: operator
  rule / R6 scope.*

### Gates (re-run; diff touches FOUNDATIONAL_PATHS — `Cargo.lock`)
- `cargo test --workspace`: **91 passed** (13 suites), 0 failed.
- `cargo fmt --all --check`: clean.
- `cargo clippy --workspace --all-targets -- -D warnings`: clean.
*Cite: B1.*

### Residual (non-blocking)
- **Leftover Czech step name.** `wifi_setup.rs` `send_commit` returns
  `Refused { step: "potvrzení" }`; every other step is English ("unlock",
  "network write"), so the operator could see "The scanner refused the potvrzení
  step." `dd2bc80` missed this one. Should fix (follow-up). *Cite: operator rule #1.*
- **Stale doc/comment wording.** `run_wifi_setup`'s doc comment still says
  "receives the Czech lines", and this handoff's Design section still says "Czech
  progress + error text" — both describe the pre-English code. Nit.
- **No regression test for the ambiguous-OK write path.** `tests/wifi_setup.rs`
  covers staged-success and refused-abort, but not a write reply of `0x2000`
  asserting no commit fires. The code is correct (SF2); a test would lock it in.
  Nit.
- **PR body Evidence is stale** (reports 85 passed and a Czech `--record` demo;
  now 91 and English). The `## What changed` append carries the current facts;
  the implementer may refresh the body.
- **R5 abbreviations** (`mac`/`ssid`/`udp`/`enpc`/`wpa2`) left as-is, proposed as
  a `docs/workflow.md` allow-list extension (operator-owned). Tracked, not blocked.

### Looks good
The rework answers every round-1 item cleanly. The passphrase seam is now testable
and tested end to end (injected reader, library-side `--record` refusal, no
`--password` argument), the write confirms strictly on `0x0000` before any commit,
and the dry-run mask covers the passphrase by offset. Gates green. The wire format
is unchanged, so the live UAT in progress stays valid.
