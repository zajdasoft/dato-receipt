# Workflow parameters — dato-receipt

The parameters of the workflow this repository declares. `AGENTS.md` carries the
declaration and points here; every canonical agent and command begins with Step 0:
read this file and honor it throughout. Project-owned — no tool writes it. It may
only add constraints to `FLE-J3` (`FLE-2J//vp/wk:gv`). The main branches are in the
declaration (`FLE-J3//t3/75`).

- **TASK_RUNNER:** `cargo` (Rust workspace); `gradle` inside `apps/android` once it exists
- **TEST_COMMANDS:**
  - full suite: `cargo test --workspace`
  - single package/module: `cargo test -p <crate>`
  - affected-only: `n/a`
- **BUILD_COMMANDS:** `cargo build --workspace`; cross-build for the box: `cargo build -p receipt-box --target aarch64-unknown-linux-gnu --release` (once the toolchain is set up)
- **LINT_COMMANDS:** `cargo fmt --all --check`; `cargo clippy --workspace --all-targets -- -D warnings`
- **FOUNDATIONAL_PATHS:** a change here means run everything and treat UAT as live:
  - `crates/receipt-core/**` — every app depends on it
  - `Cargo.toml`, `Cargo.lock`, `rustfmt.toml`
- **PROJECT_RULES_FILES:**
  - `docs/review-rules.md`
- **HANDOFF_DIR:** `docs/handoffs`
- **INTEGRATION_TEST_DIR:** `<crate>/tests/` per crate
- **UNIT_TEST_CONVENTIONS:** a `#[cfg(test)] mod tests` at the bottom of the file under test; integration tests in the crate's `tests/` directory. Hardware and external services are replaced by fakes of their traits, never by a real scanner or network in the test suite.
- **PROJECT_NOTES:**
  - Read `docs/design.md` before writing code; the receipt lifecycle and the "safe to throw away" rule live there.
  - Rust edition 2024, 2-space indentation (`rustfmt.toml`).
  - No abbreviations in identifiers (`document`, not `doc`; `configuration`, not `config`; `error`, not `err`). Allowed: `id`, `url`, `vat`, `ocr`, `pdf`, `api`, `usb`, `crn`.
  - Typed errors (`thiserror` in libraries); no `unwrap`/`expect` outside tests.
  - Minimal comments; doc comments on public items only; no section divider comments.
  - Commit messages: Conventional Commits, `type(scope): subject` (`FLE-2J//6p/uc` asks for a one-line summary).
  - User-facing text is Czech. The people using the box are not technical: messages are kind, specific, and never say "error".
  - Things that only show on the hardware (scanner, speaker, power cut) are verified in UAT in the car, not claimed from tests.
