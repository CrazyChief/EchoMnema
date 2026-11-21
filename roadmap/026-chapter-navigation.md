# T026 — Chapter list, next/previous chapter, jump

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | 028 |
| Status | `done` |

**Objective.** The reader can move between chapters and open at any chapter or sentence.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Lists and chapter rows* · *Product screen blueprints › Reader*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/ChapterListSheet.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`

## Steps

1. `FLXList` + `FLXItem` per chapter with a completion dot and word count.
2. Toolbar: chapter title (tap → sheet), "A a" typography button, overflow (book settings, translate toggle).
3. Next/previous chapter buttons in the player bar long-press menu.
4. Opening the reader accepts an optional `startAt: SentenceID?`.

## Verification

- [x] Jumping to chapter 7 scrolls so the first sentence sits 35 % from the top
  On the iPhone 15 simulator the Chapter 7 first line starts at 949 px; the reading viewport is 309–2130 px (nav-bar bottom to player-bar top). `(949 − 309) / (2130 − 309) = 0.3515` → **35.2 %** ([`026-chapter-jump.png`](../docs/evidence/026-chapter-jump.png), [`026-measure.txt`](../docs/evidence/026-measure.txt)). The same line lands for Chapter 8 after the forward skip ([`026-next-chapter.png`](../docs/evidence/026-next-chapter.png)).
- [x] Chapter sheet highlights the current chapter
  The Chapter 7 row carries the 12 % primary surface while the other seven stay on the canvas; the row also exposes its word count and a completion dot with an accessible value ([`026-chapter-sheet.png`](../docs/evidence/026-chapter-sheet.png)).
- [x] Back to library restores the grid scroll position
  Captured before pushing detail and after popping: both show `seed-22` over `seed-19` as the top row, so opening the book no longer shifts the viewport when "recent" reorders ([`026-library-scroll-before.png`](../docs/evidence/026-library-scroll-before.png), [`026-library-scroll-after.png`](../docs/evidence/026-library-scroll-after.png)). Pixel compare: 4 px anchor-rounding shift, no item change.
- [x] Matches `design/index.html` › Components and states › Lists and chapter rows — same order, same states, tonal separation without borders
  `FLXList` + `FLXItem` rows in chapter order, leading book symbol, wrapping title, word-count value, trailing completion dot, and one soft emerald current surface — no strokes or separators. `Scripts/design-lint.sh` → `design-lint: clean`; full suite `xcodebuild test` → **112 tests in 18 suites passed**, `TEST SUCCEEDED`.

## Notes

Chapter jumps must cancel in-flight TTS/translation first (task 034/042). Otherwise queued audio from the old chapter plays over the new one.
