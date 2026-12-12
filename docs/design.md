# Dato Receipt: design

Status: draft for review. Open questions are at the end.

## Goal

No receipt is ever lost, and every receipt becomes correct accounting data. A
receipt is scanned the moment it lands in your hand, read on the phone, checked
by the user on a proper screen, and turned into an ISDOC document the accountant
can import. From then on the scan and the ISDOC are the archive: thermal paper
fades, so the paper is worthless after a few months anyway.

The mobile apps are the centre. They are the first piece of mobile Dato: the
receipt flow is built so that the rest of Dato can move into the same apps
later. No side channels — no chat bots, no voice assistants, no extra computer
in the car. One app, a comfortable scan, a clear verification screen.

The software cannot guarantee that the data matches the paper. It reads, checks
what can be checked, and shows the user exactly what it read next to the scan.
Whether that matches the paper is the user's judgement, and the user confirms
it. Nothing in the product claims otherwise.

## The experience

Verča comes back to the car from the hardware store with a long receipt and
slides it into the portable scanner, which is powered from the car's USB socket.
The scanner pulls it in on its own; there is no button to press. The scan
appears in the app on her phone. Away from the car she scans with the phone's
camera instead.

A short wait while the receipt is read — a few seconds, with a calm progress
state rather than a spinner. Then the verification screen: the scan on one side,
the extracted data on the other (merchant with `IČO` and `DIČ`, date, items, VAT
breakdown by rate, total, payment method). Tapping a field highlights where on
the scan it came from. Fields the checks are unsure about are marked; she fixes
one with a tap, glances at the total, and presses **Potvrdit**.

*"Uloženo na OneDrive."* The ISDOC and the scan are stored, and the storage
confirmed it. If the phone is offline: *"Uloženo v telefonu. Nahraju, až bude
signál."* The app shows the storage state only and says nothing about the
paper: keeping or binning it is the user's concern (operator, 2026-12-12).

Rules that keep it pleasant:

- Scanning needs no button: inserting the paper starts it.
- The app joins the scanner's Wi-Fi only for the scan and leaves it afterwards;
  the user never switches networks by hand.
- The user can insert the next receipt while the previous one is being read, and
  verify them one after another.
- Kind, specific Czech messages. Never "error" without telling what to do.
- "Throw it away" is only said after the user confirmed the data and it is
  stored in two places.

## Verification

The extracted data is checked before the user sees it, and every finding is
shown on the field it concerns:

- **Arithmetic:** items add up to the total; VAT per rate matches the base by
  the coefficient method; rounding is within what a cash register produces.
- **Identity:** `IČO` passes its checksum and exists in ARES (the Czech business
  register); the merchant name and address are taken from ARES, not only from
  the paper. `DIČ` has a valid format and matches the `IČO`.
- **Plausibility:** date not in the future and not too old; currency; a receipt
  that looks like an invoice is flagged as such.
- **Image:** not blank, not cut off, sharp enough; a long receipt is complete
  from header to footer.

A field the checks confirm is shown as such; a field they doubt is highlighted
and must be looked at before confirming. The user's confirmation is recorded
with the receipt: who, when, which fields were edited.

## ISDOC

The confirmed receipt is turned into an ISDOC document (the Czech e-invoice
standard, current 6.0.x) and packed with the scan as ISDOCX, so the image and
the data travel together. The accountant imports it into Pohoda, Money or ABRA
without retyping. ISDOC generation lives in `receipt-core`, is pure, and is
tested against the official schema. Which ISDOC document type represents a
simplified tax document (`zjednodušený daňový doklad`) is settled in the core
phase.

## Architecture

```
  phone camera ──────────────┐
                             ├─▶ scan ─▶ extraction (on the phone) ─▶ checks ─▶ verification screen ─▶ confirmed
  scanner over its Wi-Fi ────┘                                                                   │
  (ESC/I-2, powered by the car)                                                                  ▼
                                               ISDOC + scan (ISDOCX) ─▶ local store ─▶ upload ─▶ OneDrive / Dato
                                                                                          │
                                                                                          ▼
                                                                             qualified timestamp (RFC 3161)
```

- **Apps:** native UI, SwiftUI on iOS and Jetpack Compose on Android, on top of
  shared Rust crates exposed through UniFFI. Native UI because scanning, camera
  and the verification screen are where the comfort is; shared Rust because the
  rules and the scanner protocol must be identical on both platforms.
- **Desktop apps (macOS, Windows):** a small app in the menu bar / system tray
  for connecting the scanner: find it over USB or Wi-Fi, set the network it
  joins (offering the computer's current Wi-Fi; on macOS the password comes from
  the Keychain with the user's approval), and show whether it is reachable. Same
  Rust crates; the tray shell is chosen when the ticket is written.
- **`receipt-core` (Rust):** receipt model, checks, ISDOC/ISDOCX generation,
  receipt lifecycle, fingerprints. Pure: no network, no storage, no platform API.
- **`scanner-escl2` (Rust):** the Epson ESC/I-2 protocol, our own implementation
  (SANE's `epsonds` backend is GPL and is only a reference for behaviour):
  capabilities, start on insert, scan up to the scanner's maximum length
  (`AMAX`), JPEG stream, page end with the real size (`pen`), cut to the paper.
  Message encoding is pure and tested against recorded exchanges; the transport
  (TCP to the scanner) sits behind a trait. Verified on the Epson DS-80W
  (`docs/spikes/2026-11-20-ds80w-network.md`); the same protocol family covers
  DS-70, ES-50, ES-55R, ES-60W and ES-65WR.
- **Scanner connection:** the scanner runs its own Wi-Fi (Wi-Fi Direct). The app
  joins it for the scan (iOS `NEHotspotConfiguration`, Android
  `WifiNetworkSpecifier`) and leaves it; mobile data keeps working meanwhile.
- **Scanner network setup:** our code sets the network the scanner joins, with no
  Epson software, along two paths: over USB (desktop apps, `scan-cli`, Android —
  never iPhone, which gives apps no USB access) and over the scanner's Wi-Fi
  Direct (every platform). The app offers the current network name; the
  password comes from the macOS Keychain with approval, otherwise the user types
  it once. How the scanner accepts it is researched in issue #4.
- **Camera scan:** the platform document scanners (VisionKit on iOS, ML Kit
  document scanner on Android).
- **Extraction, on the phone only:** platform text recognition (Apple Vision,
  ML Kit) reads the text; the on-device language model (Apple Foundation Models,
  Gemini Nano through ML Kit) structures it into the receipt model. No receipt
  leaves the phone for reading. The structure and prompts follow what Dato's
  transcription pipeline already does (`packages/infra-pipeline-ingestion` in
  `zajdasoft/dato`). Behind a trait, so Dato's server can take over later.
- **ARES:** public register lookup for `IČO`, cached.
- **Store and upload:** local, durable store on the phone; upload queue to
  OneDrive (Microsoft Graph) first, Dato later. Nothing is deleted before it is
  stored remotely.
- **Timestamp:** qualified eIDAS timestamp from a Czech trust service provider
  (PostSignum, I.CA or eIdentity), one per batch over a manifest of
  fingerprints. The fingerprint is recorded at scan time.

Receipt lifecycle, owned by `receipt-core`:

```
scanned ─▶ extracted ─▶ checked ─▶ confirmed ─▶ stored ─▶ uploaded ─▶ timestamped
   │           │                       │
   │           └─▶ extraction failed (retry, or fill in by hand)
   └─▶ rejected (unreadable: rescan)   └─▶ unconfirmed scans stay in the inbox, never deleted
```

"Throw it away" requires `confirmed` and `uploaded`. Timestamping does not
block it.

## Hardware

| Part | Choice | Why |
|------|--------|-----|
| Scanner | Epson DS-80W (owned); ES-60W as a second, newer unit | Sheet-fed, Wi-Fi Direct, ESC/I-2, paper up to 1,828.8 mm |
| Power | Car USB socket, ignition-switched | The scanner runs on USB power; no battery to keep charged |
| Phone | iPhone with on-device Apple Intelligence; Android with Gemini Nano | On-device extraction |

No computer in the car. A Raspberry Pi bridge stays as a fallback only if a
scanner model without network ESC/I-2 is ever needed.

## Phases

Each phase ends with something to try with real receipts.

**Phase 1: scanner control.** `scanner-escl2` plus a small command-line tool for
macOS and Linux (`apps/scan-cli`) that drives the scanner over Wi-Fi Direct or
USB: capabilities, start on insert, long paper up to `AMAX`, cut to the paper
from `pen`, crop to the receipt. *UAT:* at the desk and in the car — a normal
receipt, the Hornbach receipt, an A4 sheet, a strip longer than 35.5 cm,
inserting crooked.

**Phase 2: core.** `receipt-core`: model, checks (arithmetic, VAT, `IČO`
checksum, plausibility), ISDOC/ISDOCX validated against the schema, lifecycle.
*UAT:* ISDOC files of real receipts imported into the accountant's system.

**Phase 3: iOS app.** Scanner over Wi-Fi and camera scan, on-device extraction,
verification screen, ISDOCX, local store, OneDrive upload. Built and signed on a
Mac or a macOS CI runner, distributed through TestFlight.
*UAT:* a week of Verča's real receipts.

**Phase 4: Android app.** The same flow on the same crates, built from the start
to Google's car-ready rules, so it can reach the screen of cars with Google
built-in (Renault openR link) once Google opens the Car ready mobile apps program
beyond video, games and browsers: adaptive layout for wide car screens, usable
only while parked, Google Play feature requirements met. Google selects apps for
the program itself; there is no application.

**Phase 4b: desktop apps.** macOS and Windows tray apps for connecting and
setting up the scanner, once issue #4 has found how.

**Phase 5: qualified timestamp.** Batch manifests timestamped; verification tool.

**Later:** receipts longer than the scanner's 1.83 m in several parts, joined
by the app ("Pokračování předchozí účtenky?") and checked as one; Dato's server
as backend; the rest of Dato in the same apps; CarPlay (Driving Task): trip
logbook and the trip's captured receipts, read-only — the entitlement request is
drafted in `docs/carplay-entitlement-request.md`.

## Fleet (product direction)

Where this could become a product: company fleets and tradespeople. Not decided;
recorded so the prototype does not close the door.

The principle is **management by exception**. The driver only inserts the
receipt. Nobody fills in a category or a note; the manager and the accountant
see only what does not fit.

```
driver inserts receipt
  └─▶ phone + scanner: scan + extraction + confirmation + timestamp + GPS + vehicle (plate)
        └─▶ automatic classification
              ├─ paid by: company card (last 4 digits on the receipt) / own money
              ├─ category: fuel, parking, toll, material, food, other
              └─ matched to a transaction (card or fuel-card statement: amount + date + merchant)
                    ├─ everything fits ─────▶ straight to accounting
                    └─ exception ───────────▶ manager's queue
                                               (unmatched, over limit, odd place or time,
                                                own money → reimburse)
monthly: export for the accountant (Pohoda, Money, ABRA, later Dato) + timestamped manifest
```

Decisions behind it:

1. **Identity follows the vehicle, not the driver.** The scanner belongs to a plate;
   the driver comes from the vehicle schedule, optionally an NFC tap. The driver
   never logs in.
2. **Payment method read from the receipt.** Company card: done. Cash or a
   private card starts reimbursement, and the app says so ("proplatí se ti s
   výplatou"), which gives the driver a reason to scan.
3. **Matching against statements** finds lost receipts (a transaction with no
   receipt becomes a reminder) and fraud.
4. **GPS at scan time** checks the receipt's place against the vehicle's; for
   fuel it adds mileage and a tank-size plausibility check. A link to the
   vehicle logbook is a strong selling point.
5. **The manager approves exceptions only**, in one tap. If every receipt needs
   approval, the product dies.

Fleet MVP: vehicle by plate, company-card recognition, statement matching,
exception queue, monthly export. GPS checks, logbook and NFC later.

Matching, exceptions and the accountant export are Dato's domain. The apps stay
a smart input; the fleet logic lives in Dato.

## Risks

| Risk | Mitigation |
|------|-----------|
| On-device model misreads a field | Checks on every field, position highlighted on the scan, the user confirms; never "throw it away" without confirmation |
| On-device models do not support Czech, or older phones lack them | Check language and device support at the start of Phase 3; fall back to text recognition plus rule-based parsing, or Dato's server |
| User confirms by reflex | Doubtful fields must be looked at before Potvrdit is enabled; edits and confirmation recorded |
| Joining the scanner's Wi-Fi conflicts with wireless CarPlay | Test in Phase 1 UAT; CarPlay over cable as the fallback |
| Our ESC/I-2 implementation differs between scanner models | Capabilities are read from the scanner, not hard-coded; second model (ES-60W) in UAT |
| ISDOC does not fit simplified tax documents well | Settled in Phase 2 with a real import before app work |
| iOS build needs macOS | Mac with Xcode, or a macOS CI runner and TestFlight |

## Open questions

1. Who uses the apps: Verča, you, the accountant (read-only)?
2. OneDrive: whose account, which folder structure (`Účtenky/2026/11/`?).
3. Which accounting system does the accountant use, to target the ISDOC import?
4. Trust service provider and its price per timestamp.
