# T029 — Reading typography controls

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Font size, line height and font family adjustable per book and globally.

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

## Notes

Re-laying out 5 000 sentences on every slider tick will stutter. Apply the change on slider release, and preview only one paragraph while dragging.
