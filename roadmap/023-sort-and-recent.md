# T023 — Sorting and "continue listening" surface

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Recent-first default ordering, five sort options, and a continue card at the top of the library.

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

## Notes

`lastOpenedAt` must be written on every open, not only on play — otherwise the library order is driven by listening rather than by use.
