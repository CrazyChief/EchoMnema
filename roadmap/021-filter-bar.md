# T021 — Compose category × tag × completion filters

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 019, 020 |
| Unblocks | 022 |
| Status | `todo` |

**Objective.** One filter bar whose state produces a correct SwiftData query, with removable chips.

## Files

- Create: `BookReader/Features/Library/FilterBar.swift`
- Create: `BookReader/Features/Library/FilterState.swift`
- Test: `BookReaderTests/FilterQueryTests.swift`

## Steps

1. `FilterState { category: Category?, tags: Set<Tag>, completion: .any/.inProgress/.done, query: String }` — build a `#Predicate` (or fetch-all + in-memory filter when the predicate cannot express OR-within-facet).
2. Chips: category chip (single), one chip per active tag, completion chip; each removes itself on tap.
3. "Clear" link appears only when the state is non-empty.
4. Tests: seed 12 books, assert counts for every facet combination including the empty result.

## Verification

- [ ] `category=Tech AND tags⊆{ai,ios}` returns exactly the expected books
- [ ] Filter state survives navigating into a book and back
- [ ] Empty result renders `FLXEmpty` with a Clear action

## Notes

SwiftData `#Predicate` handles `contains` on to-many poorly in some iOS 17 builds. If the predicate misbehaves, fetch and filter in memory — with < 2000 books that is the correct engineering trade, and it is what the architecture assumes.
