# T019 — Categories: create, rename, reorder, assign

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 018 |
| Unblocks | 021 |
| Status | `todo` |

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
- Test: `BookReaderTests/CategoryTests.swift`

## Steps

1. CRUD on `Category` with `order` reordering (drag or move buttons).
2. Assignment from the metadata editor and from a filtered-list bulk action ("Move 12 books to …").
3. Deleting a category sets its books' category to nil ("Unsorted") and never deletes books.
4. Tests: assign, rename, delete-with-books.

## Verification

- [ ] Deleting a category containing 20 books leaves all 20 in the library
- [ ] Chips in the library filter bar reflect the new order immediately
- [ ] Matches `design/index.html` › Components and states › Lists and chapter rows — same order, same states, tonal separation without borders

## Notes

Make the delete confirmation state the book count explicitly: "Delete Tech? 20 books will move to Unsorted." Otherwise it reads as a destructive book action.
