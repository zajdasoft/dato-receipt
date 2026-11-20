# Dato Receipt: design

Status: draft for review. Open questions are at the end.

## Goal

No receipt is ever lost. A receipt is scanned the moment it lands in your hand,
in the car, without touching the phone. The box tells you when it is safe to
throw the paper away, and from then on the scan is the archive: thermal paper
fades, so the paper is worthless after a few months anyway.

## The experience

Verča parks at the hardware store, comes back with a metre-long receipt and slides
it into the scanner slot on the dashboard. The scanner pulls it through. Two
seconds later the box says, in Czech: *"Hornbach, dva tisíce sto dvacet korun.
Mám to, můžeš zahodit."* A Telegram message with the same summary and a
thumbnail arrives; CarPlay reads it aloud if the phone is connected. The receipt
goes in the bin.

If something is wrong, the box says so kindly and specifically: *"Tahle se mi
nepovedla přečíst, zkus ji prosím ještě jednou."* It never says "error".

Rules that keep it fun:

- Nothing to set up, nothing to switch on. The box starts with the car.
- One action: insert the receipt. No buttons, no phone.
- The "safe to throw away" signal is never given unless it is true.
- Monthly summary in Telegram: *"Listopad: 47 účtenek, nula ztracených."*

## Signals

| Situation | Sound / voice | Telegram |
|-----------|---------------|----------|
| Scan verified and stored in two places | "Mám to, můžeš zahodit." + summary | Summary + thumbnail |
| Scan verified, stored locally only (no signal) | "Mám to, nahraju později. Ještě nezahazuj." | Sent when online |
| Upload completed later | Short chime | "Nahráno, účtenky z garáže můžeš zahodit." |
| Scan unreadable or incomplete | "Zkus ji prosím ještě jednou." + reason | none |
| Box problem (scanner disconnected, disk full) | Specific sentence | Alert |

The "stored locally only" case needs care: the user must not throw the paper away
before the second copy exists. Phase 2 UAT decides whether the box waits, or
whether a pending-receipts tray in the car is the better habit.

## Hardware

Prototype built around the scanner we already have.

| Part | Choice | Why |
|------|--------|-----|
| Scanner | Epson DS-80W (owned) | USB powered, sheet-fed, paper up to 1,828 mm |
| Computer | Raspberry Pi 5, 4 GB | OCR of a long receipt is heavy for a Pi Zero; built-in real-time clock (needed for honest timestamps offline) |
| Power | Hard-wired 12 V to 5 V / 5 A buck converter on an ignition-switched fuse tap | Pi 5 limits USB current on weaker supplies; the scanner draws from the Pi's USB |
| Power loss | Supercapacitor or small UPS HAT | Clean shutdown when the engine stops mid-scan |
| Storage | High-endurance microSD or USB SSD | Constant small writes, car temperatures |
| Speaker | I2S amplifier (MAX98357A) + small speaker | Voice and chimes |
| Connectivity | USB LTE modem with data SIM, or phone hotspot | Phase 0 decides |
| RTC battery | Pi 5 RTC backup cell | Correct time before network is available |

Estimated cost without scanner: 3,000 to 4,500 CZK.

## Architecture

All logic is Rust. Every piece of hardware and every external service sits
behind a trait so it can be faked in tests and swapped later (another scanner,
Dato instead of OneDrive).

```
insert ─▶ Scanner ─▶ Verifier ─▶ Fingerprint ─▶ Journal (local, durable)
                        │                            │
                        ▼                            ▼
                    Notifier ◀──────────────── Upload queue ─▶ OneDrive / Dato
                                                     │
                                                     ▼
                                           Timestamp authority (RFC 3161)
```

- **Scanner** (`apps/box`): drives the DS-80W through SANE (`scanimage`). Detects
  an inserted receipt; how depends on what the driver exposes (paper sensor,
  button). Phase 0 finds out.
- **Verifier** (`receipt-core`): image checks (not blank, not cut off, sharp
  enough, plausible length) and OCR field checks (total amount, date, company id
  `IČO`/`DIČ`). OCR runs on the box with Tesseract and the Czech language model.
  The verdict and extracted fields are part of the receipt record.
- **Fingerprint** (`receipt-core`): SHA-256 of the stored image, recorded at
  scan time.
- **Journal** (`apps/box`): append-only, fsync'd record of every receipt and
  its state. The root filesystem is read-only; only the data partition is
  written, so a power cut never corrupts the system.
- **Upload queue**: retries until the receipt is confirmed stored remotely.
  OneDrive via Microsoft Graph first; Dato later.
- **Timestamp**: qualified eIDAS timestamp (RFC 3161) from a Czech trust
  service provider (PostSignum, I.CA or eIdentity). Requested as soon as the box
  is online. To keep cost down, one timestamp per batch: the box timestamps a
  manifest of fingerprints. The fingerprint is recorded at scan time, so the gap
  between scan and timestamp is visible and explainable.
- **Notifier**: offline Czech text-to-speech (Piper) through the speaker, plus
  a Telegram bot.

Receipt lifecycle, owned by `receipt-core`:

```
scanned ─▶ verified ─▶ stored locally ─▶ uploaded ─▶ timestamped
   │
   └─▶ rejected (user asked to rescan)
```

"Safe to throw away" is `uploaded`. Timestamping does not block it.

## Phases

Each phase ends with something to try in the car.

**Phase 0: hardware spike.** DS-80W on Linux: does `scanimage -L` see it, which
driver (open `epsonds` or Epson Scan 2 for ARM), does long paper work, can a
paper insert be detected. Pi powered from the car, survives ignition off.
*UAT:* in the parked car, insert a receipt, get a scan file over SSH.

**Phase 1: box MVP.** Insert, scan, verify, store locally, chime OK or rescan.
*UAT:* normal receipt, metre-long supermarket receipt, crumpled receipt from a
pocket, faded receipt, blank paper, engine off mid-scan.

**Phase 2: upload and the safe signal.** OneDrive upload, offline queue, the
"safe to throw away" rule. *UAT:* scan in a garage without signal, drive out,
get the delayed confirmation; pull the power during upload.

**Phase 3: voice and Telegram.** Czech voice summaries, Telegram messages with
thumbnails, monthly summary. *UAT:* Verča uses it for a week and rates it.

**Phase 4: qualified timestamp.** Batch manifests timestamped by a trust
service provider, verification tool. *UAT:* verify a month of receipts against
their timestamps.

**Phase 5: Android app.** Phone-camera capture for receipts outside the car,
box status, history.

**Later:** Dato as the upload target, CarPlay app (needs Apple approval),
OEM scanner module (Plustek, Avision) for a sellable product.

## Fleet (product direction)

Where this could become a product: company fleets and tradespeople. Not decided;
recorded so the prototype does not close the door.

The principle is **management by exception**. The driver only inserts the
receipt. Nobody fills in a category or a note; the manager and the accountant
see only what does not fit.

```
driver inserts receipt
  └─▶ box: scan + OCR + verification + timestamp + GPS + vehicle (plate)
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
   private card starts reimbursement, and the box says so ("proplatí se ti s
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

Matching, exceptions and the accountant export are Dato's domain. The box stays
a smart input; the fleet logic lives in Dato.

## Risks

| Risk | Mitigation |
|------|-----------|
| DS-80W not supported on Linux / ARM | Phase 0 first; fallback scanner with known SANE support |
| No way to detect an inserted receipt | Poll scanner in a loop; worst case a single big button |
| Car heat (70 °C+ in summer) | Industrial microSD, ventilated case, thermal throttling tested |
| Power cut corrupts data | Read-only root, fsync'd journal, supercap shutdown |
| OCR misreads amount | Image checks plus field plausibility; never "safe" without both copies |
| Timestamp cost | Daily batch manifests |

## Open questions

1. Who scans in the car: mainly Verča, or both? (Do we need to know who scanned?)
2. Voice from the box, Telegram, or both?
3. OneDrive: whose account, which folder structure (`Účtenky/2026/11/`?).
4. Connectivity: LTE modem with its own SIM, or phone hotspot?
5. Trust service provider and its price per timestamp.
