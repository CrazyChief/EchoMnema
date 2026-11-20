# T023 — Sorting and "continue listening" surface

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Recent-first default ordering, five sort options, and a continue card at the top of the library.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Library* · *Components and states › Book tile*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Features/Library/LibraryView.swift`
- Create: `BookReader/Features/Library/ContinueCard.swift`

## Steps

1. Sort enum: Recent (`lastOpenedAt` desc, nil last), Title, Author, Date imported, Longest (`wordCount` desc).
2. Persist the chosen sort in `@AppStorage`.
3. Continue card appears only when a book has progress and `finished == false`; primary button resumes, secondary opens the book.
4. Chapter/percent label: "ch. 3 of 18 · 24%".

## Verification

- [ ] Switching sort reorders instantly without re-import
- [ ] Continue card targets the exact persisted sentence after a cold launch
- [ ] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders

## Notes

`lastOpenedAt` must be written on every open, not only on play — otherwise the library order is driven by listening rather than by use.
