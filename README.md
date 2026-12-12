# Dato Receipt

Receipts get scanned the moment they land in your hand, read by an LLM,
confirmed by the user and turned into ISDOC for the accountant, so the paper can
go straight to the bin.

The apps are the first piece of mobile Dato. Receipts flow to OneDrive first and
into Dato later.

## Apps

| Path | What | Status |
|------|------|--------|
| `apps/ios` | iOS app (SwiftUI): scan, verify, ISDOC. | Planned |
| `apps/android` | Android app (Jetpack Compose): the same flow. | Planned |
| `apps/desktop` | macOS and Windows tray apps: connect and set up the scanner. | Planned |
| `apps/scan-cli` | Command-line tool (macOS, Linux): scanner capabilities, scan on insert, receipt image. | Phase 1 |
| `crates/scanner-escl2` | Epson ESC/I-2 scanner protocol, our own implementation: capabilities, scan session, page cut and crop. | Phase 1 |
| `crates/receipt-core` | Shared domain: receipt model, checks, ISDOC, lifecycle. Exposed to the apps through UniFFI. | Skeleton |

## Build

```bash
cargo build
cargo test
```

Design and roadmap: `docs/design.md`.

## Licence

Licensed under the Apache License 2.0 — see [`LICENSE`](LICENSE) and
[`NOTICE`](NOTICE). The licence does not cover the names "Dato" and
"Dato Účtenky", which remain Zajdasoft's.
