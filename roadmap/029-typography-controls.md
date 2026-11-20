# T029 — Reading typography controls

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Font size, line height and font family adjustable per book and globally.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Foundations and tokens › Typography* · *SwiftUI implementation contract › Reading extension*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/TypographySheet.swift`
- Create: `BookReader/DesignSystem/FLXReading.swift`

## Steps

1. `FLXSlider` for size (16–26 pt) and line height (1.3–1.9), `FLXPicker` for serif/sans.
2. Live preview paragraph updates as the slider moves.
3. Values persist per book in `BookSettings` with a global default in `@AppStorage`.
4. `FLXReading` exposes `size`, `lineSpacing`, `font(for:)` — the only place `.font(.system(...design:))` is allowed.

## Verification

- [ ] Changing size does not lose the active-sentence position
- [ ] Values persist per book across launches
- [ ] `grep -rn "design: .serif" BookReader/Features` returns only `FLXReading`
- [ ] Matches `design/index.html` › Foundations and tokens › Typography — same order, same states, tonal separation without borders

## Notes

Re-laying out 5 000 sentences on every slider tick will stutter. Apply the change on slider release, and preview only one paragraph while dragging.
