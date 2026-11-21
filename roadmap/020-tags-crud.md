# T020 — Tags with inline creation and autocomplete

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 018 |
| Unblocks | 021 |
| Status | `done` |

**Objective.** Many-to-many tags with normalised names and autocomplete while typing.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Badges and filter chips*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/TagEditor.swift`
- Test: `BookReaderTests/TagTests.swift`

## Steps

1. Tag input: `FLXTextField` + a suggestion row of existing tags filtered by prefix.
2. Normalise on save: trim, collapse whitespace, lowercase for comparison, keep the first-seen display casing.
3. Chips are removable in place; removing the last book from a tag does not delete the tag automatically (a settings action can prune orphans).
4. Tests: "Sci-Fi" and "sci-fi" resolve to one tag; adding twice is idempotent.

## Verification

- [x] A book can hold N tags and the same set survives relaunch
  `xcodebuild test -only-testing:BookReaderTests/TagTests` → `sciFiAndLowercaseSciFiResolveToOneTag()`, `surroundingAndRepeatedWhitespaceCollapses()`, `assigningTheSameTagTwiceIsIdempotent()`, `duplicateNamesInOneAssignmentCollapse()`, `bookKeepsItsTagSetAcrossContexts()`, `metadataDraftSavesTagsWithTheSameNormalisation()` and 2 more passed (**8 tests**). `bookKeepsItsTagSetAcrossContexts()` assigns `Sci-Fi, Favourite, Award Winner`, then reads them back through a fresh `ModelContext` from the same container. On the iPhone 15 / iOS 17.5 run the metadata sheet held `Award Winner` + `Sci-Fi` ([`020-tag-editor.png`](../docs/evidence/020-tag-editor.png)); after Save and `simctl launch --terminate-running-process`, the detail screen still showed both badges ([`020-detail-tags.png`](../docs/evidence/020-detail-tags.png)). Direct store check: `sqlite3 default.store "SELECT ZNAME, ZNAMEKEY FROM ZTAG; SELECT b.ZTITLE, t.ZNAME FROM ZBOOK b JOIN Z_1TAGS j ON j.Z_1BOOKS = b.Z_PK JOIN ZTAG t ON t.Z_PK = j.Z_8TAGS WHERE b.ZTITLE='dune';"` → `Award Winner|award winner`, `Sci-Fi|sci-fi`; `dune` joined to both tags.
- [x] Typing "sci" suggests the existing "Sci-Fi" tag
  `typingSciSuggestsSciFiAndHidesSelectedTags()` passed: `suggestions(for: "sci")` returns `Sci-Fi` and `Science` case-insensitively, `suggestions(for: "SCI", excluding: [Sci-Fi])` returns only `Science`, and an empty draft returns no suggestions. In the sheet, typing `sci` rendered the existing `Sci-Fi` under the field ([`020-suggest-sci.png`](../docs/evidence/020-suggest-sci.png)); already-attached tags are omitted so the row never offers a duplicate.
- [x] Matches `design/index.html` › Components and states › Badges and filter chips — same order, same states, tonal separation without borders
  The editor reuses `FLXBadge`: every attached tag is a milk `secondary` chip with a visible `×` removal action ("Sci-Fi ×", accessibility "Remove tag Sci-Fi"), and the suggestion row uses the same chip at rest. No strokes, no `.outline`, no literal colours; Save is the only emerald fill in the viewport. `Scripts/design-lint.sh` → `design-lint: clean`; `xcodebuild … build` → `BUILD SUCCEEDED`; full `xcodebuild test` → **80 tests in 14 suites passed**, `TEST SUCCEEDED`.

## Notes

Case-insensitive uniqueness needs a normalised column (e.g. `nameKey`), not a comparison in code — SwiftData has no case-insensitive unique constraint.
