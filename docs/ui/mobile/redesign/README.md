# Mobile UI redesign (design sessions 2026-12-13 and 2026-12-15)

The design for issue #31. Decided by the operator in two design sessions with
Claude on claude.ai; the canvas is
https://claude.ai/artifact/NKnqaxhkjJfCDVz5nHzxmE (page "Dato Receipt") and the
design system is https://claude.ai/artifact/7PiJs6EGT3qfUQHH6hLtUU. The canvas
stays the place where the design is edited; these are copies so the design
travels with the code.

It replaces the screens in `docs/ui/mobile/*.dc.html` (the 2026-12-05 design).

## What is here

- `boards/*.dc.html` — one screen per file, 390 pt wide (most 760 pt tall,
  settings 900). Layout, colours, copy and states. Open in a browser; images
  load from `boards/assets/`. The `support.js` they reference belongs to the
  canvas runtime and is not needed to view them. They are design files, not app
  code.
- `screens/*.jpg` — the same boards rendered at 2×, for a quick look.
- `overview.pdf` — all screens on twelve pages.
- `tokens/dato-tokens.json`, `tokens/dato-tokens.css` — the Dato design system's
  tokens (forest scene, light and dark).
- `icons/` — the mark and the app icons (SVG).
- `parking-lot.md` — what was explicitly left for later.

Copy is Czech in the boards. In code, user-facing strings are English with the
Czech in the localization layer (operator rule, see `docs/handoffs/feat-7-wifi-setup.md`).

## The design language (applies to every screen)

1. **Paper is the material.** Cards are paper (`paper`) lying on the page
   (`page`) with a soft shadow below and a 1 px light line on the top edge
   (`shadow-paper`). White is light, not a material: no pure-white surfaces
   except the receipt itself, which stays light in dark mode because it is real
   paper.
2. **An edge may catch light; a surface is never translucent.** No blur, no
   glass.
3. **Fields are the inverse of cards.** A field is pressed into the paper:
   `paper` fill, 2 px border `field-border` (same weight as the illustration's
   line), inner shadow under the top edge (`shadow-field`). Typing: border
   `accent-ink`. Error: border `overdue-ink` plus one sentence under the field.
   Filled looks like rest. Label above (13 pt semibold), hint below (12 pt,
   `ink-muted`). Never an outer shadow on a field.
4. **One filled action per screen**, borderless, with a pressed state (moves
   down 2 pt, shadow shrinks). Everything else is a text link in `accent-ink`.
   The primary action never sits disabled and grey: if input is missing, the tap
   shows what is missing.
5. **The trail.** A dashed line (1.6 pt, dash 3/5, `trail`) connects the
   illustration to the content. Dashed means "not yet", solid means "done": the
   upload progress, the history axis and the option chips that are not yet on
   the path all use it.
6. **Dark mode is night**, not inverted: the same scene at night (moon, stars),
   darker paper, the edge highlight carries the shapes.
7. **Status colours are constant** across scenes: green done/ready, amber
   waiting, coral error. The scene changes the light, the neutrals and the
   accent; the logo never changes.
8. **Type:** system font (SF) for UI, Georgia for screen titles and the voice
   lines, Fraunces for amounts. The wordmark "Dato" uses Atkinson Hyperlegible
   Next and appears only in the logo.
9. **Destructive actions never look like navigation:** "Zahodit" is coral text
   without a back chevron.

## Theme roles

Every colour on a screen comes from a role, so a scene (forest, forge, joinery)
and later the Dato server's shared theme preference can switch them:
`page`, `paper`, `paper-edge`, `ink`, `ink-muted`, `accent`, `on-accent`,
`accent-ink`, `trail`, `field-border`, plus the constant status roles
`success`/`mark-done`, `waiting`/`waiting-ink`, `overdue`/`overdue-ink`. The
scene colours (sky, ridges, forest) are part of the illustration. Values for the
forest scene are in `tokens/`; the forge and joinery values are in the boards
`ReceiptForge*` and `ReceiptJoinery*`. The default scene is forest; choosing a
scene in Settings is parked.

Mapping onto today's `DesignSystem/Tokens/Palette.swift`: `background` → `page`,
`surface` → `paper`, `accent` → `accent`, `accentText` → `accent-ink`,
`inputBorder` → `field-border`, `success`/`attention` → `mark-done`/`waiting`
(keep the status values). New: `trail`, the scene colours, the shadows.

## Decisions (operator, 2026-12-13/15)

- **A1** Receipt shares Dato's material and grammar; the landscape appears on
  capture, uploading and saved, not as a header everywhere.
- **A2** Default scene: mountains and forest. Scene choice in Settings later.
- **A4/A5** The app opens straight into capture. No home list. With a paired
  scanner the screen waits for paper and scanning starts by itself; without a
  scanner the photo path is the main action ("Vyfotit účtenku") with
  "Připojit skener" under it.
- **A6** The last receipt is a thumbnail of the real scan, bottom-left, in an
  accent circle the size of the settings button, the receipt overflowing the top
  of the circle. Tap → that receipt's detail. Settings bottom-right.
- **Waiting line.** "2 účtenky čekají na signál" appears between the two only
  when something is actually waiting.
- **A7** Check and describe stay two screens: the check is the heart of the
  process, because the goal is that the user can throw the paper away.
- **A8** The check is guided by checkpoints, found on-device (Vision text
  recognition, no LLM): IČO, DIČ, date, total, VAT recap. Each is zoomed so
  single characters are readable; a strip of the whole receipt on the left shows
  where the checkpoint is. Per checkpoint: "… je čitelné" (primary),
  "… tu není" (deliberately not on this receipt), "Nečitelné, skenovat znovu".
  With the safety catch: the user cannot continue until every checkpoint is
  confirmed or marked as absent. Local checks only (IČO check digit, DIČ shape,
  date detector, total versus VAT recap sum); a failed check flags the point.
  No registry lookup (ARES etc.) in this version. IČO and DIČ are separate
  checkpoints. The rodné číslo inside a person's DIČ never leaves the phone.
- **Describe.** One field "Co jsi koupil a k čemu"; the job number field is
  optional and switched on in Settings. The confirmed values (IČO, date, total)
  show as chips above. Primary "Uložit účtenku", with the destination under it.
- **A11** Uploading: the receipt flies along the trail as a paper plane; the
  solid part of the trail is the progress. "Nečekat a skenovat další" returns to
  capture; the receipt stays on the phone and uploads when there is signal.
  Saved: the trail is solid and ends at a mailbox with its flag up; "Uloženo",
  the path, a card with description and amount, "Naskenovat další".
- **A12** Detail: the description is an editable field right away, saved on
  leaving it (rename/update on the storage, queued when offline). State card,
  chips, full scan below. ⋯ holds Naskenovat znovu and Odstranit.
- **A13** Detail's back link goes to history ("‹ Účtenky"), as on the board.
- **A14** History is a trail: months with a summary ("Prosinec · 5 účtenek ·
  9 340 Kč"), receipts hang on a vertical dashed trail with the scan strip,
  description, amount and state; waiting ones amber, saved ones green. Search
  field at the top.
- **A15** One storage at a time, with a local cache; removing the storage
  removes the history on the phone. Settings for scanners are stored on the
  storage, so everyone saving there shares them. Target folder is picked
  ("Cílová složka"); sub-folders are built from clickable chips (Rok, Měsíc,
  Den, Zakázka, Skener, Vlastní text) with a live preview of the path.
  Changing storage asks first; it waits until pending uploads are done.
- Storages to keep in mind: OneDrive, iCloud Drive, on this iPhone, git
  repository. Copy says "Uloženo do …", never one provider's name in a fixed
  string.
- Scanners: several, named by place ("Skener v Octavii"), one per car; a user
  switches cars. The search screen is generic: "Připoj skener · Zkontroluj, že
  je zapnutý. Appka ho najde sama." After 30 s "Nedaří se? Pomůžu ti ho najít"
  leads to diagnoses: scanner on its own Wi-Fi (offer to join it with
  `NEHotspotConfiguration`), visible but silent, not visible, local network
  permission denied (open Settings).

## Screens

In scope for #31 are the screens of sections 1–6 below, light and dark, in the
forest scene. Sections 7–8 are designed and wanted, but may become their own
tickets if #31 grows too large; that split is the operator's call.

| # | Section | Boards |
|---|---------|--------|
| 1 | Capture | `Receipt`, `ReceiptNight`, `ReceiptWaiting`, `ReceiptSearch`, `ReceiptSearchNight`, `ReceiptPhone`, `ReceiptPhoneNight` |
| 2 | Check and describe | `ReceiptCheckHead`, `ReceiptCheck` (+ `Night`), `ReceiptDescribe`, `ReceiptDescribeJob`, `ReceiptDescribeNight` |
| 3 | Upload, saved, detail, history | `ReceiptUploading`, `ReceiptSaved`, `ReceiptDetail`, `ReceiptDetailPending`, `ReceiptHistory` (+ `Night`) |
| 4 | When the scanner does not connect | `ReceiptSearchHelp`, `ReceiptTrouble`, `ReceiptTroubleSilent`, `ReceiptTroubleMissing`, `ReceiptTroubleDenied` (+ `Night`) |
| 5 | Settings | `ReceiptSettings`, `ReceiptPath`, `ReceiptFolder`, `ReceiptStorageConfirm` (+ `Night`) |
| 6 | Errors and empty states | `ReceiptJam`, `ReceiptLogin`, `ReceiptFull`, `ReceiptEmptyHistory`, `ReceiptNoResults` (+ `Night`) |
| 7 | First run | `ReceiptWelcome`, `ReceiptStorage`, `ReceiptPermission`, `ReceiptHasScanner` (+ `Night`) |
| 8 | New scanner and photo capture | `ReceiptScannerFound`, `ReceiptScannerName`, `ReceiptScannerDetail`, `ReceiptPhotos` (+ `Night`) |
| — | Scenes (colours behind roles only) | `ReceiptForge*`, `ReceiptJoinery*` |
| — | Brand | `Icons.dc.html` (logo, app icons; Receipt uses the sky colour and a scanner bar) |
| — | Experiment, not in scope | `FormSupplier*` (field styles in a full form) |

Things that are drawn but not decided are listed in each board's place in the
handover protocol's Questions, not here.
