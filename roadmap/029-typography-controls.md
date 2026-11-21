# T029 — Reading typography controls

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | — |
| Status | `done` |

**Objective.** Font size, line height and font family adjustable per book and globally.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Foundations and tokens › Typography* · *SwiftUI implementation contract › Reading extension*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/TypographySheet.swift`
- Modify: `BookReader/DesignSystem/Tokens/FLXReading.swift` (already existed), `DesignSystem/Components/FLXSlider/FLXSlider.swift`, `Domain/Models/BookSettings.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`, `ParagraphView.swift`, `Features/Library/CoverPlaceholder.swift`
- Test: `BookReaderTests/TypographyTests.swift`
- Evidence: `docs/evidence/029-typography.txt`

## Steps

1. `FLXSlider` for size (16–26 pt) and line height (1.3–1.9), `FLXPicker` for serif/sans.
2. Live preview paragraph updates as the slider moves.
3. Values persist per book in `BookSettings` with a global default in `@AppStorage`.
4. `FLXReading` exposes `size`, `lineSpacing`, `font(for:)` — the only place `.font(.system(...design:))` is allowed.

## Verification

- [x] Changing size does not lose the active-sentence position
  Timeline driver kept sentence 001 active while size went 26 → 16 pt; it stayed on the 35 % line ([`09-anchor-before.png`](../docs/evidence/t029/09-anchor-before.png), [`10-anchor-after.png`](../docs/evidence/t029/10-anchor-after.png)).
- [x] Values persist per book across launches
  `simctl terminate` + relaunch kept 23 pt, then 16 pt; the SwiftData row stayed `(t029, 16.0, 1.85, sans)` ([`06-relaunch-23pt.png`](../docs/evidence/t029/06-relaunch-23pt.png), [`11-relaunch-16pt.png`](../docs/evidence/t029/11-relaunch-16pt.png), [`14-sans-persisted.png`](../docs/evidence/t029/14-sans-persisted.png)). `TypographyTests` proves two books keep independent rows across a fresh container.
- [x] `grep -rn "design: .serif" BookReader/Features` returns only `FLXReading`
  Features has no match; across `BookReader` the only match is `DesignSystem/Tokens/FLXReading.swift:48`. See [`029-typography.txt`](../docs/evidence/029-typography.txt).
- [x] Matches `design/index.html` › Foundations and tokens › Typography — same order, same states, tonal separation without borders
  Sheet order is size → line height → font; defaults 19 pt / 1.55× / serif with the documented 16–26 pt range; tonal card on background, no strokes ([`02-sheet.png`](../docs/evidence/t029/02-sheet.png), [`12-lineheight-185.png`](../docs/evidence/t029/12-lineheight-185.png), [`13-font-menu.png`](../docs/evidence/t029/13-font-menu.png)).

## Notes

Re-laying out 5 000 sentences on every slider tick will stutter. Apply the change on slider release, and preview only one paragraph while dragging.
