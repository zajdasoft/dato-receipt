# Review rules — dato-receipt (project-owned)

Walked by the reviewer after the canonical `review-rules.core.md`, category by
category. Same shape: **Trigger** — **Flag** — **Cite**. No finding without a
citation.

## Trust: stored means confirmed

- **R1** — *Trigger:* any change to the receipt lifecycle, the journal, the upload
  queue, the confirmation or the text that reports where a receipt is stored.
  *Flag:* any path on which the user is told a receipt is stored before its
  storage provider confirmed this version of the file (an earlier file at the
  same path, or a provider that cannot confirm, is not a confirmation); any
  text or code that claims the software itself guarantees the data matches the
  paper. This is a blocker: the scan may become the only copy, and only the
  user can vouch for it. *Cite:* R1, `docs/design.md` (Goal, Verification,
  Architecture).
- **R2** — *Trigger:* a change that writes receipt data or lifecycle state.
  *Flag:* a write that a power cut can leave half-done — not written through the
  journal, not synced to disk before the state is reported. *Cite:* R2.

## Architecture

- **R3** — *Trigger:* any change to `crates/receipt-core/Cargo.toml` or its
  sources. *Flag:* a dependency on hardware, network, filesystem or a platform
  API. The core is shared with Android and must stay pure. *Cite:* R3.
- **R4** — *Trigger:* new code that talks to a scanner, camera, language model,
  ARES, upload target or timestamp authority. *Flag:* it is not
  behind a trait, or the test suite reaches the real thing instead of a fake.
  *Cite:* R4.

- **R8** — *Trigger:* a change to extraction, checks or confirmation. *Flag:*
  a doubtful field that the user can confirm past without it being shown, or
  a confirmation recorded without who, when and which fields were edited.
  *Cite:* R8, `docs/design.md` (Verification).

## Code

- **R9** — *Trigger:* any change under `crates/scanner-escl2`. *Flag:* code
  copied or translated from SANE (GPL) instead of written from observed
  behaviour; scanner limits hard-coded instead of read from the scanner's
  capabilities. *Cite:* R9, `docs/design.md` (Architecture).
- **R5** — *Trigger:* any Rust diff. *Flag:* `unwrap`/`expect` outside tests;
  abbreviated identifiers (list in `docs/workflow.md`, PROJECT_NOTES); red
  `cargo fmt --check` or `cargo clippy -D warnings`. *Cite:* R5.

## Experience

- **R6** — *Trigger:* new or changed user-facing text (app UI, box feedback).
  *Flag:* text that is not Czech, says "error"/"chyba" without telling the user
  what to do, or blames the user. *Cite:* R6.
- **R7** — *Trigger:* a pull request that changes what the user sees or does.
  *Flag:* the description shows no result — a screenshot, an extraction
  result, a generated ISDOC, a log of a box run. *Cite:* R7.
