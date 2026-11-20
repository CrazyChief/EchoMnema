# T019 — Categories: create, rename, reorder, assign

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 018 |
| Unblocks | 021 |
| Status | `todo` |

**Objective.** One primary category per book, manageable from the library and the metadata editor.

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

## Notes

Make the delete confirmation state the book count explicitly: "Delete Tech? 20 books will move to Unsorted." Otherwise it reads as a destructive book action.
