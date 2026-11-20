# Dato Receipt

Receipts are scanned the moment they land in your hand, verified, timestamped and
stored, so the paper can go straight to the bin. Monorepo for every related app.
This file is a map and states no rule of its own (`FLE-QS//rf/y7`).

## Workflow

This repository is worked under `FLE-J3`.

- **Trunk:** `main`
- **Environment branches:** `n/a`
- **Direct paths:** `n/a`
- **Parameters:** `docs/workflow.md`

## Where things are

- `crates/receipt-core` — shared, platform-independent receipt domain.
- `apps/box` — the in-car box (Rust, Raspberry Pi).
- `apps/android` — the Android app (Kotlin, Gradle; not in the Cargo workspace).
- `docs/design.md` — product and architecture design; read it before writing code.
- `docs/workflow.md` — workflow parameters: commands, test conventions, project notes.
- `docs/review-rules.md` — this project's review rules, walked after the canon's core rules.
- `docs/handoffs/` — handover protocols, one per ticket branch.
