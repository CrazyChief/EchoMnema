# T020 — Tags with inline creation and autocomplete

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 018 |
| Unblocks | 021 |
| Status | `todo` |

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

- [ ] A book can hold N tags and the same set survives relaunch
- [ ] Typing "sci" suggests the existing "Sci-Fi" tag
- [ ] Matches `design/index.html` › Components and states › Badges and filter chips — same order, same states, tonal separation without borders

## Notes

Case-insensitive uniqueness needs a normalised column (e.g. `nameKey`), not a comparison in code — SwiftData has no case-insensitive unique constraint.
