# T021 — Compose category × tag × completion filters

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 019, 020 |
| Unblocks | 022 |
| Status | `todo` |

**Objective.** One filter bar whose state produces a correct SwiftData query, with removable chips.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Filters* · *Product and experience principles › One obvious next action*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/FilterBar.swift`
- Create: `BookReader/Features/Library/FilterState.swift`
- Test: `BookReaderTests/FilterQueryTests.swift`
- Create: `BookReader/Features/Library/FiltersSheet.swift`

## Steps

1. `FilterState { category: Category?, tags: Set<Tag>, completion: .any/.inProgress/.done, query: String }` — build a `#Predicate` (or fetch-all + in-memory filter when the predicate cannot express OR-within-facet).
2. Chips: category chip (single), one chip per active tag, completion chip; each removes itself on tap.
3. "Clear" link appears only when the state is non-empty.
4. Filters sheet — blueprint `design/index.html` › Product screen blueprints › Filters: single-select categories → multi-select tags → completion segmented control → sort → `Clear` → primary "Show N books". The count updates live with localised plural rules, and the sheet uses `FLXSheet` (24 pt top corners, solid fallback for Reduce Transparency).
5. Tests: seed 12 books, assert counts for every facet combination including the empty result.

## Verification

- [ ] `category=Tech AND tags⊆{ai,ios}` returns exactly the expected books
- [ ] The filters sheet shows the live count with correct Ukrainian plurals (1 книга / 3 книги / 5 книг)
- [ ] Sheet order matches the blueprint: category, tags, completion, sort, Clear, primary
- [ ] Filter state survives navigating into a book and back
- [ ] Empty result renders `FLXEmpty` with a Clear action
- [ ] Matches `design/index.html` › Product screen blueprints › Filters — same order, same states, tonal separation without borders

## Notes

SwiftData `#Predicate` handles `contains` on to-many poorly in some iOS 17 builds. If the predicate misbehaves, fetch and filter in memory — with < 2000 books that is the correct engineering trade, and it is what the architecture assumes.
