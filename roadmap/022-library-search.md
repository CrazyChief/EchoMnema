# T022 — Search across title, author, tags, category

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 021 |
| Unblocks | — |
| Status | `todo` |

**Objective.** A search field that survives diacritics and case, and composes with filters.

## Files

- Create: `BookReader/Features/Library/LibrarySearch.swift`
- Test: `BookReaderTests/SearchTests.swift`

## Steps

1. Use `FLXSearch` bound to `FilterState.query`.
2. Normalise both sides with `folding(options: [.caseInsensitive, .diacriticInsensitive])` so "Zelenskyi" matches "Зеленський" romanisation typos and "cafe" matches "café".
3. Search runs over a cached array of (title, author, tagNames, categoryName) built per fetch — not per keystroke.
4. Debounce 150 ms.

## Verification

- [ ] Typing "shev" finds "Шевченко" if the author field contains it, and matches case-insensitively
- [ ] No dropped frames while typing in a 60-book library

## Notes

Do not re-query SwiftData per keystroke: each fetch rehydrates relationships. Build the index array once per library change.
