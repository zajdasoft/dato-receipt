# Handoff: demo — find the scanner by itself, folder template, one storage (#21)

**Branch:** `feat/21-demo-connect` (stacked on `feat/16-storage-providers`, PR #17)
**Issue:** #21 — https://github.com/zajdasoft/dato-receipt/issues/21
**Pull request:** #22 (draft) — https://github.com/zajdasoft/dato-receipt/pull/22
**Started:** 2026-12-06
**Status:** in-progress

**Deadline:** a TestFlight build the operator can install tonight; demo is 2026-12-07. Keep it small and safe. The scan path that works in build 12 must not regress.

## Scope (from the issue)

1. **Scanner discovery.** Try these in order: the last good address, then `192.168.223.1`, then a sweep of the local subnets (`bridge100` when the phone is the hotspot, `en0`, other interfaces from `getifaddrs`, capped at a /24) on TCP 1865. Confirm with an ESC/I-2 session, then remember the address. Manual address override stays in Nastavení, "automaticky" by default. No entitlements.
2. **Folder template per storage.** Default `Účtenky/{YYYY}/{MM}`; tokens `{YYYY}`, `{MM}`, `{M}`; validation (not empty, no `..`, no leading `/`, no empty segment). Show the real path on Uloženo and in the detail.
3. **Nastavení → Úložiště as a single choice** with a checkmark. OneDrive sign-in and sign-out go on a separate row.

## Tasks

- [ ] Failing tests:
  - Discovery: fake link plus fake interface list. Cover the order, first answer wins, cancellation, the /24 cap, and that the hotspot /28 sweeps `.1`–`.14` minus the phone's own address.
  - Template expansion and validation.
  - Storage single-choice view model.
- [ ] `ScannerDiscovery` service behind a protocol (R4). Network interfaces come through a small protocol (real `getifaddrs` implementation plus a fake). `NetworkScanner` uses discovery when the address is "automatic". It remembers the last good address and still honours a manual override.
- [ ] `NSLocalNetworkUsageDescription` (cs/en, `project.yml` + `InfoPlist.strings`): covers the hotspot and any Wi-Fi.
- [ ] Folder template: replace the hard-coded `rootFolder` in `ReceiptFileNameBuilder`. Each storage provider gets a template setting, and the providers and labels use the expanded folders.
- [ ] Nastavení: template field under Úložiště, the single-choice UI, "Adresa: automaticky" with an override. cs and en strings.
- [ ] Screenshots light and dark for the changed Nastavení and Uloženo screens.
- [ ] CI green. Tell cowork the head SHA; cowork pushes `testflight/*`.

## Notes

- The operator's template is `Accounting/{YYYY}/invoices/{MM}/accepted`. Month folders are assumed two-digit (`{MM}`). `{M}` exists in case they are not.
- Sweep tuning: about 300 ms connect timeout, around 32 in parallel. The hotspot /28 should finish well under a second, a /24 in a few seconds.
- Do not touch the ESC/I-2 session logic or the Rust crates.
- No attribution trailers or footers anywhere (operator rule).

## Questions
