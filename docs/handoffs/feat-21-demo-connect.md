# Handoff: demo — find the scanner by itself, folder template, one storage (#21)

**Branch:** `feat/21-demo-connect` (stacked on `feat/16-storage-providers`, PR #17)
**Issue:** #21 — https://github.com/zajdasoft/dato-receipt/issues/21
**Pull request:** #22 (draft) — https://github.com/zajdasoft/dato-receipt/pull/22
**Started:** 2026-12-06
**Status:** completed

**Deadline:** a TestFlight build the operator can install tonight; demo is 2026-12-07. Keep it small and safe. The scan path that works in build 12 must not regress.

## Scope (from the issue)

1. **Scanner discovery.** Try these in order: the last good address, then `192.168.223.1`, then a sweep of the local subnets (`bridge100` when the phone is the hotspot, `en0`, other interfaces from `getifaddrs`, capped at a /24) on TCP 1865. Confirm with an ESC/I-2 session, then remember the address. Manual address override stays in Nastavení, "automaticky" by default. No entitlements.
2. **Folder template per storage.** Default `Účtenky/{YYYY}/{MM}`; tokens `{YYYY}`, `{MM}`, `{M}`; validation (not empty, no `..`, no leading `/`, no empty segment). Show the real path on Uloženo and in the detail.
3. **Nastavení → Úložiště as a single choice** with a checkmark. OneDrive sign-in and sign-out go on a separate row.

## Tasks

- [x] Failing tests: `a717129`
  - Discovery: fake link plus fake interface list. Cover the order, first answer wins, cancellation, the /24 cap, and that the hotspot /28 sweeps `.1`–`.14` minus the phone's own address.
  - Template expansion and validation.
  - Storage single-choice view model.
- [x] `ScannerDiscovery` service behind a protocol (R4). `8da0cf9` Network interfaces come through a small protocol (real `getifaddrs` implementation plus a fake). `NetworkScanner` uses discovery when the address is "automatic". It remembers the last good address and still honours a manual override.
- [x] `NSLocalNetworkUsageDescription` (cs/en, `project.yml` + `InfoPlist.strings`): covers the hotspot and any Wi-Fi. `540c515`
- [x] Folder template: replace the hard-coded `rootFolder` in `ReceiptFileNameBuilder`. Each storage provider gets a template setting, and the providers and labels use the expanded folders. `b7ae621`
- [x] Nastavení: template field under Úložiště, the single-choice UI, "Adresa: automaticky" with an override. cs and en strings. `58732c6` (docs `9b5c3b2`)
- [x] Screenshots light and dark for the changed Nastavení and Uloženo screens. Checked from the `ios-screenshots` artifact of run 47673540122 (head `15a1f7b`; every UI test passed there). Nastavení (`07-nastaveni`, `-onedrive`, `-sablona`, each with `-dark`): single choice with checkmark, sign-in/out on its own card, Složka field with token help, real path under it, "Adresa: automaticky / Skener jsem našel na …". Uloženo (`05-ulozeno`, `-dark`, `-sablona`, `-v-telefonu`): real path, operator template expands to `OneDrive › Accounting › 2026 › invoices › 12 › accepted`; on-phone still says keep the paper (R1). Cosmetic only: in `07-nastaveni-sablona` the large title overlaps the status-bar clock, because the screenshot was taken while the scroll was still settling. That is a capture artifact, not a layout bug, so left alone.
- [x] CI green. Tell cowork the head SHA; cowork pushes `testflight/*`. Green on `f665432` (iOS job 146164455456, 2026-12-06 17:07Z). Commits after it touch only this handoff.

## Notes

- The operator's template is `Accounting/{YYYY}/invoices/{MM}/accepted`. Month folders are assumed two-digit (`{MM}`). `{M}` exists in case they are not.
- Sweep tuning: about 300 ms connect timeout, around 32 in parallel. The hotspot /28 should finish well under a second, a /24 in a few seconds.
- Do not touch the ESC/I-2 session logic or the Rust crates.
- No attribution trailers or footers anywhere (operator rule).

## Questions
Q (2026-12-06): The checkpoint after the failing tests was folded into the deadline instruction (tests through to green CI tonight); the tests are listed in the commit for review.
Q (2026-12-06, resumed run): Operator scope note: the scanner joining the phone's hotspot is no longer the target. Discovery stays as implemented (last address, Direct, subnet sweep); nothing more is added for the hotspot. The hotspot wording already shipped (`Wi-Fi nebo hotspot`, `NSLocalNetworkUsageDescription`) is left as is.

## CI log

- 2026-12-06 `bba7fff`: iOS job cancelled (superseded by the `15a1f7b` push).
- 2026-12-06 `15a1f7b`: iOS job failed: 221/222 light tests passed and the dark walk passed. Failure: `SampleServicesTests.testTheSampleScannerKeepsAnEditedAddress`. This build-12 test expected an emptied address field to keep the last typed address; under this ticket an empty field means automatic (Decisions), and `SampleScanner`/`NetworkScanner` agree. The test was stale, not the code, so it is fixed in `621d13c`. The `FlowUITests` folder-field change in `15a1f7b` passed.
- 2026-12-06 `f665432`: iOS job success (light suite and dark walk).

## Decisions (implementer, 2026-12-06)

- Confirmation by ESC/I-2 is the scan's own session: discovery only finds an address that answers on 1865; `NetworkScanner` remembers it once `open()` succeeds. No extra open/finish round trip before the scan (the DS-80W already needs a 1 s settle after a bare TCP probe, kept).
- Keys: `scanner.address` (build 12's address in use) now holds the last good address, so after the update every phone starts in automatic mode and tries its old address first; the typed override is a new key `scanner.manualAddress`. Empty field = automatic.
- Timeouts: 800 ms for the remembered and Direct addresses, 300 ms per sweep address, 32 in parallel.
- Sweep leaves out `lo*`, `pdp_ip*` (cellular), `utun*`, `ipsec*` (VPN), loopback and 169.254/16; duplicates and the phone's own addresses are skipped.
- A scan reuses the answer of a connection check in flight rather than searching again; a scan while `connection == .connected` skips the search (build-12 path unchanged).
- Template: a `.` segment is allowed (only `..` refused, as specified); whitespace-only segments count as empty. A receipt corrected after the template changed is stored under the new template (old file deleted as before).
- Single choice: tapping a row chooses; sign-in/out is a second card with one row per provider that needs sign-in (also in the first-save question). Accessibility ids kept (`storage.choose.*`, `storage.inUse.*`, `storage.signIn.*`, `storage.signOut.*`).
- Texts changed beyond the template/address rows because they became wrong: `scan.wifiNote`, `scan.problem.notReachable`, `scan.problem.connectionLost` (no longer DIRECT-only), `storage.onThisPhone.summary` (no hard-coded Účtenky), `settings.storage.location` (now the real path), `settings.scanner.connection` ("Wi-Fi nebo hotspot").

## UAT

- **Findings, build 13 (TestFlight), operator's iPhone** — relayed by the session that built the stack; confirmed by the operator in the design session 2026-12-12 ("ano zapiš"):
  1. The first save needs a loading indicator.
  2. The list shows "Čeká na nahrání" both for no signal and for signed out of OneDrive; the two states are to be told apart.
  3. The delete prompt says "z OneDrive" even for the on-phone folder.
  Under the feature freeze (session record `docs/sessions/2026-12-12-ios-stack.md`) these are recorded, not fixed here; the operator decides where they go.

## Resolution (2026-12-12)

Design session record: `docs/sessions/2026-12-12-ios-stack.md` (PR #29). Operator: "ano, dej to tam.."

- The implementer's Decisions (2026-12-06) are confirmed.
- Acceptance 1 changed in the issue body: scanner and phone on the same Wi-Fi; the app confirms storage (no paper message).

## Commit log

- `a717129` test(ios): scanner discovery, folder template, single storage choice (#21, failing)
- `8da0cf9` feat(ios): find the scanner by itself on Direct, hotspot or shared Wi-Fi
- `540c515` feat(ios): local network wording covers any Wi-Fi and the hotspot
- `b7ae621` feat(ios): folder template per storage provider
- `58732c6` feat(ios): Nastavení - one storage, its folder, the scanner found by itself
- `9b5c3b2` docs(ios): folder template and scanner discovery in the README and provider docs
- `bba7fff` chore(handoff): #21 tasks ticked, decisions logged, CI pending
- `15a1f7b` test(ios): bring the folder field into view before placing the cursor
- `621d13c` test(ios): an empty address field on the sample scanner means automatic
- `f665432` chore(handoff): #21 screenshots checked, stale sample-scanner test fixed, CI log

## Notes back to cowork

- Green head for TestFlight: `f665432` (the iOS code is the same at the branch head; later commits are handoff-only). `testflight/*` was not pushed; that is cowork's step.
- The build-12 address test was stale after the "empty field = automatic" decision; fixed in the test, no app change.
- Hotspot is no longer the target (operator). Discovery still sweeps `bridge100` when present. That is harmless, but if the hotspot is dropped for good, a later ticket could remove the hotspot mention from `settings.scanner.connection` and `NSLocalNetworkUsageDescription`.
- The `07-nastaveni-sablona` screenshot catches the large title mid-collapse. A later ticket could make the screen walk wait for scrolling to settle before taking it.
- On hardware only (UAT): discovery on Direct and on shared Wi-Fi, and that a phone updated from build 12 finds the scanner on its old address first.
