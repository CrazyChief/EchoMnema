# T023 — Sorting and "continue listening" surface

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | — |
| Status | `done` |

**Objective.** Recent-first default ordering, five sort options, and a continue card at the top of the library.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Library* · *Components and states › Book tile*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Features/Library/LibraryView.swift`
- Create: `BookReader/Features/Library/ContinueCard.swift`

## Steps

1. Sort enum: Recent (`lastOpenedAt` desc, nil last), Title, Author, Date imported, Longest (`wordCount` desc).
2. Persist the chosen sort in `@AppStorage`.
3. Continue card appears only when a book has progress and `finished == false`; primary button resumes, secondary opens the book.
4. Chapter/percent label: "ch. 3 of 18 · 24%".

## Verification

- [x] Switching sort reorders instantly without re-import
  The sort picker exposes Recent · Title · Author · Date imported · Longest ([`023-sort-options.png`](../docs/evidence/023-sort-options.png)). `xcodebuild test -only-testing:BookReaderTests/FilterQueryTests` → **15 tests passed**, including `recentSortUsesLastOpenedAndPutsUnopenedLast`, `authorAndDateImportedSortTheirOwnWay` and `longestSortUsesWordCountThenTitle`. Selecting Title re-rendered the same 81 imported books: recent order put Шевченко Кобзар first ([`023-continue-card.png`](../docs/evidence/023-continue-card.png)); Title order put Book01/Book02 first ([`023-sorted-title.png`](../docs/evidence/023-sorted-title.png)). The choice survives a cold launch — `plutil -p …/Library/Preferences/com.crazychief.bookreader.plist` → `"library.sort" => "title"`.
- [x] Continue card targets the exact persisted sentence after a cold launch
  The card is rendered only from the newest unfinished `ReadingProgress` row (`ContinueCard.latest`); `continueCardTargetsNewestUnfinishedSentence()` asserts the target and its `sentenceIndex`, and `noContinueCardWithoutUnfinishedProgress()` keeps finished/untouched books out. After terminating and relaunching the simulator app, [`023-sorted-title.png`](../docs/evidence/023-sorted-title.png) still shows **Шевченко Кобзар — ch. 2 of 2 · 5%**, and `sqlite3 … ZREADINGPROGRESS` → `81|1|0|0` (book 81, chapter 1, sentence 0, unfinished) — the same row the card was built from. Tapping the card/open path stamps recency and leaves that row untouched.
- [x] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders
  [`023-continue-card.png`](../docs/evidence/023-continue-card.png) follows search → filter bar → continue card → adaptive two-column grid → import → tabs; card and tiles use `theme.colors.card` on `background` with `theme.radius.lg`, no stroke or shadow, and exactly one emerald primary action (Continue). The card hides when a filter is active instead of pointing at a filtered-out book. `Scripts/design-lint.sh` → `design-lint: clean`; full suite `xcodebuild test` → **103 tests in 16 suites passed**, `TEST SUCCEEDED`.

## Notes

`lastOpenedAt` must be written on every open, not only on play — otherwise the library order is driven by listening rather than by use. Both `LibraryView.open` and `BookDetailView`'s appearance record it: opening Book01 changed its `ZLASTOPENEDAT` from `NULL` to `816950178.7` ([`023-open-stamps-recency.png`](../docs/evidence/023-open-stamps-recency.png)).

