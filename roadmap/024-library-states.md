# T024 — Empty, loading, error and toast states

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Every library surface has a designed state instead of a blank screen.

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

## Notes

Toasts stack: importing 5 files must not queue 5 identical toasts — collapse to "Imported 4 of 5" with a detail on tap.
