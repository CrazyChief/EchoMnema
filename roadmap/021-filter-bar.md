# T021 — Compose category × tag × completion filters

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 019, 020 |
| Unblocks | 022 |
| Status | `done` |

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

- [x] `category=Tech AND tags⊆{ai,ios}` returns exactly the expected books
  `xcodebuild test -only-testing:BookReaderTests/FilterQueryTests` → **10 tests passed**. With the 12-book seed, `selectedTagsCombineWithOrInsideTheFacet()` asserts Tech + {ai, ios} = `Dune, Neuromancer, Snow Crash` (3), and `everyFacetCombinesAndAnEmptyResultIsPossible()` asserts Tech + {ai, ios} + Done = `Snow Crash` exactly. Selections inside the tag facet are OR; facets are AND. The UI run selected Tech + ai + ios + Done and the grid showed only `Snow Crash` ([`021-library-filtered.png`](../docs/evidence/021-library-filtered.png), [`021-filters-1.png`](../docs/evidence/021-filters-1.png)).
- [x] The filters sheet shows the live count with correct Ukrainian plurals (1 книга / 3 книги / 5 книг)
  With the app language set to `uk`, selecting nothing → **12 книг**, Tech + ai + ios → **3 книги**, then Done → **1 книга**; the primary label followed (`Показати 12 книг` / `3 книги` / `1 книга`) ([`021-filters-sheet.png`](../docs/evidence/021-filters-sheet.png), [`021-filters-3.png`](../docs/evidence/021-filters-3.png), [`021-filters-1.png`](../docs/evidence/021-filters-1.png)). `ukrainianCountUsesLocalisedPluralRules()` covers 1 книга / 3 книги / 5 книг plus the 11 and 21 exceptions; English stays `1 book / 12 books`.
- [x] Sheet order matches the blueprint: category, tags, completion, sort, Clear, primary
  Rendering order is Category → Tags → Completion segmented control → Sort picker → `Clear` (only when a filter is active) → primary "Show N books". The empty-state sheet has no Clear; the selected sheet shows it between Sort and the primary ([`021-filters-sheet.png`](../docs/evidence/021-filters-sheet.png), [`021-filters-1.png`](../docs/evidence/021-filters-1.png)).
- [x] Filter state survives navigating into a book and back
  Unsorted was selected, leaving 2 books; opening `Meditations` ([`021-detail.png`](../docs/evidence/021-detail.png)) and returning left `✓ Unsorted`, `Move 2 books to…`, and the same 2 tiles in place ([`021-after-return.png`](../docs/evidence/021-after-return.png)).
- [x] Empty result renders `FLXEmpty` with a Clear action
  Unsorted + fiction returned **0 книг** in the sheet ([`021-filters-empty.png`](../docs/evidence/021-filters-empty.png)); after Show, the library rendered `FLXEmpty` with "No books match these filters", one recovery action `Clear filters`, and the active chips ([`021-empty-library.png`](../docs/evidence/021-empty-library.png)).
- [x] Matches `design/index.html` › Product screen blueprints › Filters — same order, same states, tonal separation without borders
  `Scripts/design-lint.sh` → `design-lint: clean`. The sheet uses `FLXSheet` (24 pt top corners, solid background under Reduce Transparency), `FLXBadge` chips (emerald selected with a checkmark, milk neutral), `FLXSegmentedControl`, `FLXPicker`, and one primary `FLXButton`; separation is tonal only. Chips remove in place: tapping `✓ fiction` dropped it and returned the 2 unsorted books with Clear still visible ([`021-library-chips.png`](../docs/evidence/021-library-chips.png)). Full suite: `xcodebuild test` → **90 tests in 15 suites passed**, `TEST SUCCEEDED`.

## Notes

SwiftData `#Predicate` handles `contains` on to-many poorly in some iOS 17 builds. If the predicate misbehaves, fetch and filter in memory — with < 2000 books that is the correct engineering trade, and it is what the architecture assumes.

`FilterState.category` uses the existing `CategoryFilter` (`.all` / `.unsorted` / `.category`) rather than `Category?`, because `nil` cannot distinguish "All" from "Unsorted". The `query` field is stored and matched here; T022 owns the search UI. The result count follows the user's preferred language because the bundle ships no Ukrainian localisation yet.
