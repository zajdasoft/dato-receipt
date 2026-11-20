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
| `apps/box` | In-car scanner box: Raspberry Pi + USB document scanner, powered by the car; scans go to the app. | Planned |
| `crates/receipt-core` | Shared domain: receipt model, checks, ISDOC, lifecycle. Exposed to the apps through UniFFI. | Skeleton |

## Build

```bash
cargo build
cargo test
```

Design and roadmap: `docs/design.md`.
