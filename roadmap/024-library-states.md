# T024 — Empty, loading, error and toast states

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Every library surface has a designed state instead of a blank screen.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Empty and recovery states* · *Components and states › Toasts and errors* · *Components and states › Progress and loading*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/LibraryEmptyViews.swift`
- Modify: `BookReader/Features/Library/LibraryView.swift`

## Steps

1. Empty library: `FLXEmpty` (icon `books.vertical`, title "No books yet", description, primary "Import books").
2. Filtered-empty: `FLXEmpty` with "Nothing matches these filters" + secondary "Clear filters".
3. Importing: skeleton tiles (`FLXSkeleton`) under the grid + per-file `FLXToast` on completion.
4. Import failure: `FLXToast` with the file name and the specific reason (DRM, needsOCR, corrupt).

## Verification

- [ ] All four states reachable and visually correct on device
- [ ] No state shows a bordered container or a default grey placeholder
- [ ] Matches `design/index.html` › Components and states › Empty and recovery states — same order, same states, tonal separation without borders

## Notes

Toasts stack: importing 5 files must not queue 5 identical toasts — collapse to "Imported 4 of 5" with a detail on tap.
