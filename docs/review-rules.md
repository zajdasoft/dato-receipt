# Review rules — dato-receipt (project-owned)

Walked by the reviewer after the canonical `review-rules.core.md`, category by
category. Same shape: **Trigger** — **Flag** — **Cite**. No finding without a
citation.

## Trust: the paper goes in the bin

- **R1** — *Trigger:* any change to the receipt lifecycle, the journal, the upload
  queue, the confirmation or the notifier. *Flag:* any path on which the user is
  told the receipt can be thrown away before the user confirmed the scan and it
  is stored in two places (local journal and remote); any text or code that
  claims the box itself guarantees the scan matches the paper. This is a
  blocker: the paper fades, the scan is the only copy, and only the user can
  vouch for it. *Cite:* R1, `docs/design.md` (Goal, Signals, Receipt lifecycle).
- **R2** — *Trigger:* a change that writes receipt data or lifecycle state.
  *Flag:* a write that a power cut can leave half-done — not written through the
  journal, not synced to disk before the state is reported. *Cite:* R2.

## Architecture

- **R3** — *Trigger:* any change to `crates/receipt-core/Cargo.toml` or its
  sources. *Flag:* a dependency on hardware, network, filesystem or a platform
  API. The core is shared with Android and must stay pure. *Cite:* R3.
- **R4** — *Trigger:* new code that talks to a scanner, OCR engine, upload
  target, timestamp authority, speaker or messaging service. *Flag:* it is not
  behind a trait, or the test suite reaches the real thing instead of a fake.
  *Cite:* R4.

## Code

- **R5** — *Trigger:* any Rust diff. *Flag:* `unwrap`/`expect` outside tests;
  abbreviated identifiers (list in `docs/workflow.md`, PROJECT_NOTES); red
  `cargo fmt --check` or `cargo clippy -D warnings`. *Cite:* R5.

## Experience

- **R6** — *Trigger:* new or changed user-facing text (voice, Telegram, app UI).
  *Flag:* text that is not Czech, says "error"/"chyba" without telling the user
  what to do, or blames the user. *Cite:* R6.
- **R7** — *Trigger:* a pull request that changes what the user sees, hears or
  does. *Flag:* the description shows no result — a scan, OCR output, a log of a
  box run, a recording. *Cite:* R7.
