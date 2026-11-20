# T022 — Search across title, author, tags, category

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 021 |
| Unblocks | — |
| Status | `todo` |

**Objective.** A search field that survives diacritics and case, and composes with filters.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Library* · *Content, localization, accessibility › Accessibility contract*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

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
- [ ] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders

## Notes

Do not re-query SwiftData per keystroke: each fetch rehydrates relationships. Build the index array once per library change.
