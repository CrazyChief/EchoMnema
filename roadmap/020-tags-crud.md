# T020 — Tags with inline creation and autocomplete

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 018 |
| Unblocks | 021 |
| Status | `todo` |

**Objective.** Many-to-many tags with normalised names and autocomplete while typing.

## Files

- Create: `BookReader/Features/Library/TagEditor.swift`
- Test: `BookReaderTests/TagTests.swift`

## Steps

1. Tag input: `FLXTextField` + a suggestion row of existing tags filtered by prefix.
2. Normalise on save: trim, collapse whitespace, lowercase for comparison, keep the first-seen display casing.
3. Chips are removable in place; removing the last book from a tag does not delete the tag automatically (a settings action can prune orphans).
4. Tests: "Sci-Fi" and "sci-fi" resolve to one tag; adding twice is idempotent.

## Verification

- [ ] A book can hold N tags and the same set survives relaunch
- [ ] Typing "sci" suggests the existing "Sci-Fi" tag

## Notes

Case-insensitive uniqueness needs a normalised column (e.g. `nameKey`), not a comparison in code — SwiftData has no case-insensitive unique constraint.
