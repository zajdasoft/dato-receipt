# Handoff: iOS — redesign the UI to the Dato design language (#31)

**Branch:** `feat/31-ios-redesign` (stacked on `feat/21-demo-connect`, PR #22)
**Issue:** #31 — https://github.com/zajdasoft/dato-receipt/issues/31
**Pull request:** #32 (draft) — https://github.com/zajdasoft/dato-receipt/pull/32
**Started:** 2026-12-15 (handover written; no code yet)
**Status:** not started

**Start condition:** implementation begins only after the stack #10 → #15 → #17
→ #22 is merged into `main`. Then rebase or merge this branch onto `main`
(merge commit) and start from there.

## Scope

The design is in `docs/ui/mobile/redesign/`. Read its `README.md` first: the
design language, the theme roles, the decisions A1–A15 and the list of screens.
`screens/*.jpg` and `overview.pdf` give a quick look; `boards/*.dc.html` are the
source of truth for layout, copy and states. Copy in the boards is Czech; in code
it is English with the Czech in the localization layer.

In scope: sections 1–6 of the README's screen table, light and dark, forest
scene. Sections 7–8 (first run, new scanner, photos in parts) are designed; if
they make this ticket too large, ask the operator whether to split
(`FLE-J3//xj/su/jg`), do not split on your own.

Out of scope: everything in `docs/ui/mobile/redesign/parking-lot.md`
(registry lookup, several own IČO, choosing a scene, the field controls beyond the
text field, GPS supplier, the app's own logo inside the app), the forge and
joinery scenes beyond keeping colours behind roles, and the `FormSupplier*`
experiment.

## Tasks

- [ ] Theme roles in `DesignSystem/Tokens`: add `trail`, `paperEdge` highlight,
  `fieldBorder`, the shadows (`shadow-paper`, `shadow-field`, pressed button) and
  the scene colours for the forest landscape, light and night. Map the existing
  `Palette` per the README's table; keep the status values. Tests in
  `ThemeTests`/`ThemeUsageTests` for every new role, both modes.
- [ ] Components: paper card with edge highlight; the pressed-in field (rest,
  typing, error, filled); the one filled button with pressed state; text link;
  dashed trail (horizontal and vertical, solid part as progress); chips;
  round icon button (settings); last-receipt thumbnail in an accent circle with
  the receipt overflowing the top.
- [ ] Illustrations: forest landscape (day and night, moon and stars), scanner
  waiting for paper, phone, paper plane on the trail, mailbox with flag. Vector
  (SwiftUI `Shape`/`Path`), drawn from the boards. Scene as one parameter so
  forge and joinery can be added later.
- [ ] Capture as the start screen (`Receipt`, `ReceiptWaiting`, `ReceiptPhone`,
  `ReceiptSearch`): replaces the home list. Thumbnail of the last receipt → its
  detail; gear → settings; waiting line only when something waits.
- [ ] Guided check (`ReceiptCheckHead`, `ReceiptCheck`): on-device text
  recognition (Vision) finds the five checkpoints; zoom per checkpoint, strip of
  the whole receipt with a marker; per point "čitelné" / "tu není" / "skenovat
  znovu"; the safety catch; the local checks (IČO check digit, DIČ shape, date,
  total against VAT sum). Pure logic in tests first.
- [ ] Describe (`ReceiptDescribe`, `ReceiptDescribeJob`): one field, confirmed
  values as chips, optional job number behind a setting.
- [ ] Uploading and saved (`ReceiptUploading`, `ReceiptSaved`): plane along the
  trail as progress, "Nečekat a skenovat další"; mailbox, path, card.
- [ ] Detail (`ReceiptDetail`, `ReceiptDetailPending`): description editable in
  place, saved on leaving the field (rename on the storage, queued offline).
- [ ] History as a trail (`ReceiptHistory`, `ReceiptEmptyHistory`,
  `ReceiptNoResults`): months with summary, search.
- [ ] Scanner troubleshooting (`ReceiptSearchHelp`, `ReceiptTrouble*`): "Nedaří
  se?" after 30 s, four diagnoses.
- [ ] Settings (`ReceiptSettings`, `ReceiptPath`, `ReceiptFolder`,
  `ReceiptStorageConfirm`): one storage, target folder picker, path builder
  with chips and live preview, confirmation guarded by pending uploads. Scanner
  settings stored on the storage.
- [ ] Errors (`ReceiptJam`, `ReceiptLogin`, `ReceiptFull`).
- [ ] UI tests and CI screenshots of every changed screen, light and dark.
  Compare each against its `screens/*.jpg`.
- [ ] CI green; record the run here.

## Notes

- The design replaces `docs/ui/mobile/*.dc.html` (2026-12-05). Do not delete the
  old files in this ticket; ask the operator.
- Review rules (`docs/review-rules.md`) still hold, R1 included: the copy never
  invites throwing the paper away before the receipt is uploaded.
- The real receipt scan in `boards/assets/` (Schrama) is in the public repo with
  the operator's consent (2026-12-15).
- Fonts: system font for UI; Georgia for titles and voice lines; Fraunces for
  amounts. Bundling Fraunces (OFL) is a licence change in `NOTICE`; ask first.
- No attribution trailers or footers anywhere (operator rule).

## Questions

Q (2026-12-15, design handover): Where the boards and the README disagree, the
boards win for layout and copy, the README for behaviour. If a board shows
something the README does not decide (e.g. exact animation timing), record your
choice here.
Q (2026-12-15, design handover): Scanner settings stored on the storage (A15)
need a file format and a place on the storage. Not designed; propose it here
before building it.
Q (2026-12-15, design handover): Removing the storage removes the history on the
phone (A15). Confirm the wording of that warning with the operator; it is not on
a board.

## Decisions (operator, 2026-12-13/15, design sessions)

Recorded in `docs/ui/mobile/redesign/README.md` § Decisions.

## CI log

## UAT
