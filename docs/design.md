# Dato Receipt: design

Status: draft for review. Open questions are at the end.

## Goal

No receipt is ever lost, and every receipt becomes correct accounting data. A
receipt is scanned the moment it lands in your hand, read by an LLM, checked by
the user on a proper screen, and turned into an ISDOC document the accountant
can import. From then on the scan and the ISDOC are the archive: thermal paper
fades, so the paper is worthless after a few months anyway.

The mobile apps are the centre. They are the first piece of mobile Dato: the
receipt flow is built so that the rest of Dato can move into the same apps
later. No side channels — no chat bots, no voice assistants. One app, a
comfortable scan, a clear verification screen.

The software cannot guarantee that the data matches the paper. It reads, checks
what can be checked, and shows the user exactly what it read next to the scan.
Whether that matches the paper is the user's judgement, and the user confirms
it. Nothing in the product claims otherwise.

## The experience

Verča comes back from the hardware store with a metre-long receipt. She opens
the app and scans it with the phone, several shots for a long one, stitched into
one image. In the car she can slide it into the scanner box instead, and the
scan appears in the app on its own.

A short wait while the receipt is read — a few seconds, with a calm progress
state rather than a spinner. Then the verification screen: the scan on one side,
the extracted data on the other (merchant with `IČO` and `DIČ`, date, items, VAT
breakdown by rate, total, payment method). Tapping a field highlights where on
the scan it came from. Fields the checks are unsure about are marked; she fixes
one with a tap, glances at the total, and presses **Potvrdit**.

*"Uloženo. Papír můžeš vyhodit."* The ISDOC and the scan are stored. If the phone
is offline: *"Uloženo v telefonu, nahraju, až bude signál. Papír si zatím nech."*

Rules that keep it pleasant:

- Scanning starts in one tap from wherever the app is.
- The wait for the LLM is honest and short; the user can scan the next receipt
  while the previous one is being read, and verify them one after another.
- Kind, specific Czech messages. Never "error" without telling what to do.
- "Throw it away" is only said after the user confirmed the data and it is
  stored in two places.

## Verification

The extracted data is checked before the user sees it, and every finding is
shown on the field it concerns:

- **Arithmetic:** items add up to the total; VAT base times rate gives the VAT
  for each rate; rounding is within what a cash register produces.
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
tested against the official schema.

To check in Phase 0: which ISDOC document type and fields represent a
simplified tax document (`zjednodušený daňový doklad`), and what the accounting
systems we target actually import.

## Architecture

```
          phone camera ─┐
                        ├─▶ scan ─▶ extraction (LLM) ─▶ checks ─▶ verification screen ─▶ confirmed
  scanner box (car) ────┘                                                          │
                                                                                   ▼
                                                      ISDOC + scan (ISDOCX) ─▶ local store ─▶ upload ─▶ OneDrive / Dato
                                                                                                │
                                                                                                ▼
                                                                                   qualified timestamp (RFC 3161)
```

- **Apps:** native UI, SwiftUI on iOS and Jetpack Compose on Android, on top of
  one shared Rust core exposed through UniFFI. Native UI because scanning,
  camera and the verification screen are where the comfort is; shared core
  because the rules must be identical on both platforms.
- **`receipt-core` (Rust):** receipt model, checks, ISDOC/ISDOCX generation,
  receipt lifecycle, fingerprints. Pure: no network, no storage, no platform API.
- **Camera scan:** the platform document scanners (VisionKit on iOS, ML Kit
  document scanner on Android): edge detection, perspective correction,
  multi-shot for long receipts.
- **Extraction:** a vision-capable LLM reads the image and returns structured
  data with the position of each field on the image. Behind a trait. The target
  is Dato's own LLM service (self-hosted, `infra-llm`); for the prototype, an
  LLM API. On-device text recognition gives an instant preview while the LLM
  works, and is cross-checked against the LLM's result.
- **ARES:** public register lookup for `IČO`, cached.
- **Store and upload:** local, durable store on the phone; upload queue to
  OneDrive (Microsoft Graph) first, Dato later. Nothing is deleted before it is
  stored remotely.
- **Timestamp:** qualified eIDAS timestamp from a Czech trust service provider
  (PostSignum, I.CA or eIdentity), one per batch over a manifest of
  fingerprints. The fingerprint is recorded at scan time.
- **Scanner box (`apps/box`):** Raspberry Pi with the Epson DS-80W, powered by
  the car. It only scans: a light and a short sound tell the scan worked, and
  the image goes to the phone. Pairing and transport (phone hotspot with local
  discovery, or through the backend) are decided in the box phase.

Receipt lifecycle, owned by `receipt-core`:

```
scanned ─▶ extracted ─▶ checked ─▶ confirmed ─▶ stored ─▶ uploaded ─▶ timestamped
   │           │                       │
   │           └─▶ extraction failed (retry, or fill in by hand)
   └─▶ rejected (unreadable: rescan)   └─▶ unconfirmed scans stay in the inbox, never deleted
```

"Throw it away" requires `confirmed` and `uploaded`. Timestamping does not
block it.

## Hardware (scanner box)

| Part | Choice | Why |
|------|--------|-----|
| Scanner | Epson DS-80W (owned) | USB powered, sheet-fed, paper up to 1,828 mm |
| Computer | Raspberry Pi 5, 4 GB | Built-in real-time clock; headroom for image processing |
| Power | Hard-wired 12 V to 5 V / 5 A buck converter on an ignition-switched fuse tap | The scanner draws from the Pi's USB |
| Power loss | Supercapacitor or small UPS HAT | Clean shutdown when the engine stops mid-scan |
| Storage | High-endurance microSD or USB SSD | Constant small writes, car temperatures |
| Feedback | Status LED + buzzer | Scan worked or not; everything else is on the phone |

Estimated cost without scanner: 2,500 to 4,000 CZK.

## Phases

Each phase ends with something to try with real receipts.

**Phase 0: spikes.**
(a) Extraction: 30 real receipts (normal, metre-long, crumpled, faded, foreign),
two or three LLMs, measured against hand-typed truth; ISDOC document type for a
simplified tax document. Doable entirely in the cloud.
(b) Scanner: DS-80W on Linux and ARM (`scanimage -L`, long paper, paper-insert
detection).
*UAT:* the extraction table for the 30 receipts; a scan file from the DS-80W.

**Phase 1: core.** `receipt-core`: model, checks (arithmetic, `IČO` checksum,
plausibility), ISDOC/ISDOCX generation validated against the schema, lifecycle.
*UAT:* ISDOC files from the Phase 0 receipts imported into the accountant's
system.

**Phase 2: iOS app.** Camera scan, extraction, verification screen, ISDOCX,
local store, OneDrive upload. Built and signed on a Mac or through a macOS CI
runner, distributed through TestFlight.
*UAT:* a week of Verča's real receipts.

**Phase 3: Android app.** The same flow on the same core, built from the start
to Google's car-ready rules, so it can reach the screen of cars with Google
built-in (Renault openR link) once Google opens the Car ready mobile apps program
beyond video, games and browsers: adaptive layout for wide car screens, usable
only while parked (verification happens parked anyway), Google Play feature
requirements met. Google selects apps for the program itself; there is no
application.

**Phase 4: scanner box.** The box scans in the car; the scan appears in the app.
*UAT:* engine off mid-scan, garage without signal, metre-long receipt.

**Phase 5: qualified timestamp.** Batch manifests timestamped; verification tool.

**Later:** Dato's server as extraction and storage backend; the rest of Dato in
the same apps; OEM scanner module for a sellable box; CarPlay (Driving Task):
trip logbook and the trip's captured receipts, read-only, never verification
while driving — the entitlement request is drafted in
`docs/carplay-entitlement-request.md`.

## Fleet (product direction)

Where this could become a product: company fleets and tradespeople. Not decided;
recorded so the prototype does not close the door.

The principle is **management by exception**. The driver only inserts the
receipt. Nobody fills in a category or a note; the manager and the accountant
see only what does not fit.

```
driver inserts receipt
  └─▶ box or phone: scan + extraction + confirmation + timestamp + GPS + vehicle (plate)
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

1. **Identity follows the vehicle, not the driver.** The box belongs to a plate;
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
| LLM misreads a field | Checks on every field, position highlighted on the scan, the user confirms; never "throw it away" without confirmation |
| User confirms by reflex | Doubtful fields must be looked at before Potvrdit is enabled; edits and confirmation recorded |
| Receipts sent to a third-party LLM | Prototype only, with the operator's consent; target is Dato's self-hosted LLM |
| ISDOC does not fit simplified tax documents well | Phase 0 checks the document type and a real import before any app work |
| iOS build needs macOS | Mac with Xcode, or a macOS CI runner and TestFlight |
| DS-80W not supported on Linux / ARM | Box is Phase 4; the apps do not depend on it |
| Power cut in the car corrupts data | Read-only root, synced writes, supercap shutdown |

## Open questions

1. Who uses the apps: Verča, you, the accountant (read-only)?
2. LLM for the prototype: which provider is acceptable for real receipts?
3. OneDrive: whose account, which folder structure (`Účtenky/2026/11/`?).
4. Which accounting system does the accountant use, to target the ISDOC import?
5. Trust service provider and its price per timestamp.
