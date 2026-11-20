# CLAUDE.md

Guidance for Claude Code working in this repository.

## Product

Dato Receipt makes sure no receipt gets lost. The first product is an in-car box
(Raspberry Pi + USB document scanner, powered by the car): insert a receipt, the
box scans it, verifies the scan (amount, date and company id readable; image not
blank, cut off or blurred), fingerprints and timestamps it (qualified eIDAS
timestamp), stores it locally and uploads it, then tells the user it is safe to
throw the paper away. Thermal paper fades, so the scan is the archive: the "safe
to throw away" signal may only be given once the scan is verified and stored in
two places.

The people using it are not technical. Delight matters: every feature is judged
by how it feels in the car, not only by passing tests.

## Layout

Monorepo for all related apps.

- `crates/` shared Rust libraries. `receipt-core` is the platform-independent
  domain; it must not depend on hardware, network or storage.
- `apps/box` Rust binary for the Raspberry Pi box.
- `apps/android` Kotlin Android app (Gradle build, not in the Cargo workspace).
- `docs/` design documents.

Hardware and external services (scanner, OCR, upload targets, timestamp
authority, notifications) sit behind traits, so they can be swapped and faked in
tests.

## Commands

```bash
cargo build
cargo test
cargo fmt --check
cargo clippy --all-targets -- -D warnings
```

## Workflow

- Never commit to `main` directly; every change goes through a PR.
- Small PRs. Each PR description shows the result, not only the code: a scan,
  OCR output, a log of the box run, a recording of the sound.
- Each phase ends with something that can be tried in the car. UAT scenarios
  come from real life: a metre-long supermarket receipt, a crumpled one from a
  pocket, a faded one, a garage without signal, the engine switched off mid-scan.

## Conventions

- Rust edition 2024, 2-space indentation (`rustfmt.toml`).
- No abbreviations in identifiers: `document` not `doc`, `configuration` not
  `config`, `error` not `err`. Allowed: `id`, `url`, `vat`, `ocr`, `pdf`, `api`,
  `usb`, `crn`.
- Errors are typed (`thiserror` in libraries); no `unwrap` outside tests.
- Tests live next to the code they test.
- Minimal comments; doc comments on public items only. No section divider
  comments.

## Commit conventions

Conventional Commits: `type(scope): subject`, then a body explaining the why when
it is not obvious. Types: `feat`, `fix`, `refactor`, `chore`, `docs`, `test`.
Commits use the committer's own configured git identity.
