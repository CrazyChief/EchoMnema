# T019 — Categories: create, rename, reorder, assign

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 018 |
| Unblocks | 021 |
| Status | `done` |

**Objective.** One primary category per book, manageable from the library and the metadata editor.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Lists and chapter rows*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/CategoryPicker.swift`
- Create: `BookReader/Features/Settings/CategoriesSheet.swift`
- Modify: `BookReader/Features/Library/LibraryView.swift` (category chips, bulk move, management entry)
- Modify: `BookReader/Features/Library/MetadataEditorView.swift` (ordered category picker)
- Modify: `BookReader/DesignSystem/Components/FLXSheet/FLXSheet.swift` (item-based presentation)
- Test: `BookReaderTests/CategoryTests.swift`

## Steps

1. CRUD on `Category` with `order` reordering (drag or move buttons).
2. Assignment from the metadata editor and from a filtered-list bulk action ("Move 12 books to …").
3. Deleting a category sets its books' category to nil ("Unsorted") and never deletes books.
4. Tests: assign, rename, delete-with-books.

## Verification

- [x] Deleting a category containing 20 books leaves all 20 in the library
  `xcodebuild test -only-testing:BookReaderTests/CategoryTests` → `deletingCategoryWithTwentyBooksKeepsEveryBook()` passed; after `CategoryStore.delete` a fresh `ModelContext` fetches **20 books**, **0 categories**, and every book has an empty `categories` array. The UI run assigned all 20 seeded books to Tech through "Move 20 books to…", then deleted Tech from the sheet. The confirmation read **"Delete Tech? 20 books will move to Unsorted. Books are never deleted."** ([`019-delete-confirm.png`](../docs/evidence/019-delete-confirm.png)); after Delete the library still shows the 20 tiles and the Tech chip is gone ([`019-library-after-delete.png`](../docs/evidence/019-library-after-delete.png)). Direct store check: `sqlite3 … 'SELECT COUNT(*) FROM ZBOOK;'` → `20`; `SELECT ZNAME, ZORDER FROM ZCATEGORY ORDER BY ZORDER;` → `History|0`, `Fiction|1`; `SELECT COUNT(*) FROM Z_1CATEGORIES;` → `0`; titles still run `Book01`…`Book20`.
- [x] Chips in the library filter bar reflect the new order immediately
  Categories created in order `Tech, History, Fiction` rendered the same chip order ([`019-library-chips.png`](../docs/evidence/019-library-chips.png)). Moving History up in the sheet (move buttons) and closing it produced `History, Tech, Fiction` on the library chips with no relaunch ([`019-library-reordered.png`](../docs/evidence/019-library-reordered.png)); the sheet rows and counts were captured in the same pass ([`019-categories.png`](../docs/evidence/019-categories.png)). Both the chips and the metadata editor read the same `@Query(sort: \Category.order)`; the order is renumbered to `0…n-1` after every move and delete (`renamePersistsAndReorderNormalizesOrder()` asserts `[0, 1, 2]`).
- [x] Matches `design/index.html` › Components and states › Lists and chapter rows — same order, same states, tonal separation without borders
  Rows use `FLXItem(variant: .muted)` in an `FLXItemGroup`: title, supporting book count, trailing actions, tonal separation with no strokes. Category chips use `FLXBadge` (emerald when selected, milk otherwise) in single-select order `All → categories → Unsorted`; tapping the active chip clears the filter. The category picker inside the metadata sheet lists `Unsorted → History → Fiction` in stored order ([`019-category-menu.png`](../docs/evidence/019-category-menu.png)), and saving `History` puts the badge on the detail screen ([`019-detail-history.png`](../docs/evidence/019-detail-history.png)). The bulk action is the filtered-list button "Move 20 books to…" ([`019-move-books.png`](../docs/evidence/019-move-books.png)). `Scripts/design-lint.sh` → `design-lint: clean`; `xcodebuild … build` → `BUILD SUCCEEDED`; full `xcodebuild test` → **72 tests in 13 suites passed**, `TEST SUCCEEDED` (4 new in `CategoryTests`).

## Notes

Make the delete confirmation state the book count explicitly: "Delete Tech? 20 books will move to Unsorted." Otherwise it reads as a destructive book action.

`Book.categories` stays the inverse of `Category.books`; assignment always writes a single-element array, so a book can never end up in two categories. Delete clears each membership before `context.delete(category)` — the books are never in the delete set. `Category.order` is normalised after every move and delete so the chips and the picker never depend on insertion order.

Bulk move is scoped to the filtered list: it appears only while a category or Unsorted filter is active, and the sheet states the count ("Move 20 books to…"). Reached from a tile, the same sheet moves one book. Categories are managed from the library toolbar; the metadata editor uses the same ordered picker.

The sheet originally paired a boolean with the books array and opened with `Move 0 books to`; `FLXSheet` now has an item-based `flxSheet(item:)` overload, so the sheet is built from the value that opened it.
