# Mobile UI design (reference)

Copies of the artboards of the approved design canvas
(https://claude.ai/artifact/4Yzem31yRa1RDCD6JGscvD), kept here so the design
travels with the code. Each `.dc.html` is one screen at 390 × 844 pt: layout,
colours, Czech copy and behaviour (e.g. `Verify.dc.html` enables Potvrdit only
after the doubtful field is tapped). They are design files, not app code; the
canvas stays the place where the design is edited.

| File | Screen |
|------|--------|
| `Main.dc.html` | 1 · Účtenky — history, Skenovat (scanner state inside), Vyfotit, settings gear |
| `Scan.dc.html` | 2 · Skenování — insert the receipt, starts on its own |
| `Review.dc.html` | 3 · Je čitelná? — full scan, pinch to zoom; Ano, pokračovat / Naskenovat znovu / Zahodit |
| `Describe.dc.html` | 4 · Popiš svůj nákup — required text; Uložit disabled while empty |
| `Done.dc.html` | 5 · Uloženo (Tweak `offline` for the not-yet-uploaded variant) |
| `Detail.dc.html` | 6 · Detail from history — description, date, state, scan; ⋯ menu: Naskenovat znovu, Opravit popis, Odstranit |
| `Settings.dc.html` | 7 · Nastavení — scanner, OneDrive account and folder, version |

Simplified on 2026-12-05: no reading of the receipt, no fields, no ISDOC. The
dark palette lives in the app's Theme (dark mode was added in the app, not in
these files).

Palette: background `#F5F6F3`, surface `#FFFFFF`, border `#DDE1DA`, ink
`#15181A`, secondary text `#4A5056` / `#5B6168`, accent `#1F5F4F`, success
`#1F6B45` on `#DCEFE3`, attention `#8A4B08` on `#FDF1D6` (border `#E8C77A`),
in-progress `#1E4C8A` on `#E7EEF8`. Type: Inter in the canvas; the app uses
the system font (SF Pro) at the same sizes and weights.
