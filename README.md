# Dato Receipt

Receipts get scanned the moment they land in your hand, are checked that the
scan is complete and readable, timestamped, and stored, so the paper can go
straight to the bin.

Part of the Dato family. Receipts flow to OneDrive first and into Dato later.

## Apps

| Path | What | Status |
|------|------|--------|
| `apps/box` | In-car box: Raspberry Pi + USB document scanner, powered by the car. Insert a receipt, hear "got it, you can throw it away". | Planned |
| `apps/android` | Android app (Kotlin): camera or scanner capture, box status. | Planned |
| `crates/receipt-core` | Shared domain: receipt model, scan verification rules, fingerprints. | Skeleton |

## Build

```bash
cargo build
cargo test
```

Design and roadmap: `docs/design.md`.
