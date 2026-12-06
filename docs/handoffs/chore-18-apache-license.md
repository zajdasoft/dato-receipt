# Handoff: license the repository under Apache 2.0 (#18)

**Branch:** `chore/18-apache-license` (off `origin/main`)
**Issue:** #18 — https://github.com/zajdasoft/dato-receipt/issues/18
**Pull request:** (draft, filled in by cowork)
**Started:** 2026-12-06
**Status:** not-started

## Scope (from the issue)

The repository went public on 2026-12-06. Publish it under the Apache License 2.0. "Dato" and "Dato Účtenky" stay Zajdasoft's names (§6 grants no trademark rights). Out of scope: per-file licence headers, CLA, CONTRIBUTING, dependency licence audit.

## Tasks

- [ ] `LICENSE` at the root: the unmodified Apache License 2.0 text (https://www.apache.org/licenses/LICENSE-2.0.txt), byte-identical. Do not fill in the appendix boilerplate.
- [ ] `NOTICE` at the root:
      ```
      Dato Receipt
      Copyright 2026 Zajdasoft

      "Dato" and "Dato Účtenky" are names of Zajdasoft. The Apache License
      grants no permission to use them (section 6).
      ```
- [ ] Cargo: `license = "Apache-2.0"` in `[workspace.package]`, `license.workspace = true` in every member crate. Verify with `cargo metadata --no-deps` and keep `cargo build`/`cargo test` green.
- [ ] `README.md`: a short "Licence" section linking `LICENSE` and `NOTICE`, one sentence about the names.
- [ ] `AGENTS.md` "Where things are": one line for `LICENSE` / `NOTICE`.

## Notes

- Copyright holder is "Zajdasoft" as the operator agreed in chat; no legal suffix.
- Docs/metadata only — no iOS/Android source changes, so the iOS job should skip.
- Commits: `chore(license): …`, `docs(readme): …`.

## Questions
