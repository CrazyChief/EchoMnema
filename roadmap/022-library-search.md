# T022 — Search across title, author, tags, category

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 021 |
| Unblocks | — |
| Status | `done` |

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

- [x] Typing "shev" finds "Шевченко" if the author field contains it, and matches case-insensitively
  `xcodebuild test -only-testing:BookReaderTests/SearchTests` → **8 tests passed**. `romanisedQueryFindsCyrillicAuthor()` seeds author `Тарас Шевченко` and asserts `shev`, `SHEV`, `Shevchenko` and `шев` all match. `romanisationMatchesZelenskyi()` asserts `zelenskyi`/`Zelenskyi`/`Зеленський` match `Володимир Зеленський`, and `diacriticsFoldOnBothSides()` asserts `cafe`/`CAFÉ`/`anais` match `Café Society` / `Anaïs Nin`. A 60-book import then found the `Шевченко Кобзар` tile from the romanised query `shevchenko` ([`022-search-shevchenko.png`](../docs/evidence/022-search-shevchenko.png)).
- [x] No dropped frames while typing in a 60-book library
  Measured on the physical iPhone 14 (Release build with the DEBUG harness) with the debounced apply enabled: **`shev` 12/12 runs and `kobzar` 8/8 runs held 60 fps with 0 frames over 20 ms** (max 17.8 / 18.1 ms); the typing-only control was 12/12 and 10/10. Full output: [`022-search-bench.txt`](../docs/evidence/022-search-bench.txt). The update now fits one frame because the per-tile context menu became one shared action sheet, `Clear` no longer appears/disappears with the query, `BookTile` dropped `FLXCard`'s `AnyView` layer and is `Equatable`, and the filtered pass runs once per render. `sixtyBookIndexAbsorbsAKeystrokeBurst()` builds a 60-book index and answers a whole keystroke burst in **0.024 s**.
- [x] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders
  Order is large title → search → Filters/chips row → adaptive grid → import action → tabs ([`022-search-shevchenko.png`](../docs/evidence/022-search-shevchenko.png)). The field is `FLXSearch` (native searchable, emerald tint); the native field's clear control handles the query, while the `Clear` link appears only when category/tag/completion is active. Tiles are a tonal card surface with no border, and long-press still offers Open / Edit metadata / Move to category / Delete from one shared action sheet. `Scripts/design-lint.sh` → `design-lint: clean`; full suite → **98 tests in 16 suites passed**, `TEST SUCCEEDED`.

## Notes

Do not re-query SwiftData per keystroke: each fetch rehydrates relationships. Build the index array once per library change.
