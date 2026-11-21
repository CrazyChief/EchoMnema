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
- Create: `BookReader/Domain/ReadingPosition.swift`
- Create: `BookReader/Features/Reader/ResumeView.swift`
- Test: `BookReaderTests/ReadingPositionTests.swift`

## Steps

1. Sort enum: Recent (`lastOpenedAt` desc, nil last), Title, Author, Date imported, Longest (`wordCount` desc).
2. Persist the chosen sort in `@AppStorage`.
3. Continue card appears only when a book has progress and `finished == false`; primary button resumes, secondary opens the book.
4. Chapter/percent label: "ch. 3 of 18 · 24%".

## Verification

- [x] Switching sort reorders instantly without re-import
  The sort picker exposes Recent · Title · Author · Date imported · Longest ([`023-sort-options.png`](../docs/evidence/023-sort-options.png)). `xcodebuild test -only-testing:BookReaderTests/FilterQueryTests` → **15 tests passed**, including `recentSortUsesLastOpenedAndPutsUnopenedLast`, `authorAndDateImportedSortTheirOwnWay` and `longestSortUsesWordCountThenTitle`. Selecting Title re-rendered the same 81 imported books: recent order put Шевченко Кобзар first ([`023-continue-card.png`](../docs/evidence/023-continue-card.png)); Title order put Book01/Book02 first ([`023-sorted-title.png`](../docs/evidence/023-sorted-title.png)). The choice survives a cold launch — `plutil -p …/Library/Preferences/com.crazychief.bookreader.plist` → `"library.sort" => "title"`.
- [x] Continue card targets the exact persisted sentence after a cold launch
  **Continue** builds a `ReadingPosition` from the persisted `(chapterIndex, sentenceIndex)`, clamps a stale row to the nearest real sentence, and pushes `ResumeView`, which loads `text.json` and shows the sentence at that `SentenceID`; **Open book** still pushes `BookDetailView`. After a cold launch, tapping Continue opened [`023-resume-sentence.png`](../docs/evidence/023-resume-sentence.png) at **ch. 2 of 2 · 5% — “This is a seeded book for the T022 typing benchmark.”, sentence 1 of 21**. The same values in the store: `sqlite3 … ZREADINGPROGRESS` → `81|1|0|0`, and the chapter 1 / sentence 0 entry in that book's `text.json` is the identical string. `ReadingPositionTests` → **4 tests passed**, including exact chapter/sentence targeting, stale-index clamping and document resolution; `ContinueCard.latest` still excludes finished and untouched books. Opening **Open book** shows the detail screen instead ([`023-open-book-detail.png`](../docs/evidence/023-open-book-detail.png)).
- [x] Matches `design/index.html` › Product screen blueprints › Library — same order, same states, tonal separation without borders
  [`023-continue-card.png`](../docs/evidence/023-continue-card.png) follows search → filter bar → continue card → adaptive two-column grid → import → tabs; card and tiles use `theme.colors.card` on `background` with `theme.radius.lg`, no stroke or shadow, and exactly one emerald primary action (Continue). The card hides when a filter is active instead of pointing at a filtered-out book. `Scripts/design-lint.sh` → `design-lint: clean`; full suite `xcodebuild test` → **107 tests in 17 suites passed**, `TEST SUCCEEDED`.

## Notes

`lastOpenedAt` must be written on every open, not only on play — otherwise the library order is driven by listening rather than by use. Both `LibraryView.open` and `BookDetailView`'s appearance record it: opening Book01 changed its `ZLASTOPENEDAT` from `NULL` to `816950178.7` ([`023-open-stamps-recency.png`](../docs/evidence/023-open-stamps-recency.png)).

