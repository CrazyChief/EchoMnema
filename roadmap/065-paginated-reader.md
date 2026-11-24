# T065 — Add a paginated reading mode with page turning

| | |
|---|---|
| Phase | P10 — Pages and PDF structure |
| Depends on | 062, 027, 029 |
| Unblocks | 053, 055 |
| Status | `done` |

**Objective.** The reader offers a real page-flip mode: one screen of text per page, turned by tap or swipe, with a page counter, the spoken sentence's page turning itself during narration, and the printed source page kept as a separate, clearly-labelled fact.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Reader* · *Reading: system serif* · *Foundations and tokens › Motion*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/PageLayoutEngine.swift`
- Create: `BookReader/Features/Reader/PaginatedReaderView.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift` (mode switch; continuous mode untouched)
- Modify: `BookReader/Domain/Models/BookSettings.swift` (reading mode per book)
- Modify: `design/index.html` (paginated reader chrome + turn transition)
- Modify: `docs/03-design-spec.md` (page counter, secondary printed-page label, transition, reduced-motion rule)
- Create: `BookReaderTests/PageLayoutEngineTests.swift`
- Modify: `BookReader/Features/Library/LibraryView.swift` (debug open-by-title hook for seeded evidence)
- Create: `docs/evidence/065-paginated-reader.txt`

## Steps

1. Pagination is a projection, not a document fact. Lay out one chapter at a time with a CoreText framesetter over the same attributed string the continuous reader uses (`FLXReading` attributes — never a second type model), inside a page rect derived from the content area. Cache the result keyed by `bookID + chapter index + text hash + content width + content height + body size + line spacing + serif toggle`. Identical inputs must produce identical breaks on every launch — that is a test, not an expectation.
2. Build a sentence→page map during layout, held in memory and rebuilt on repagination. Highlight, cursor, narration and progress all read that one map; no second source of truth for "which page is sentence X on".
3. Narration turns the page: when the spoken sentence's page differs from the displayed page, transition to it before the highlight lands. Uses T027's highlight and T035's timeline; the turn must never lag behind the voice by more than one sentence.
4. Navigation: tap zones (left third back, right third forward, middle toggles chrome) **and** horizontal swipe; a page counter `n / M` in the footer. Where T062 supplies a printed page, show it as secondary text with its own label ("стор. 42 друк." / "print p. 42") — never merged into `n / M`, never used interchangeably.
5. Repagination on type change (T029), rotation and Dynamic Type: anchor the *first visible sentence*, not the page number, and keep the cursor's page in view. A repagination must not throw the reader back to page 1, and the counter must update in the same frame.
6. Overflow safety: a single unbreakable token longer than the line (URL, ISBN, a long hyphenated compound) wraps by character instead of clipping. The last page of a chapter turns into the first page of the next chapter, not into a blank page.
7. Translated and interleaved display (T044) paginate exactly what is displayed, so translated lines count toward the measured height — a page must never overflow because a translation arrived after layout.
8. Motion: add the turn transition to `design/index.html` and `docs/03-design-spec.md` (duration, easing, no page-curl). Respect Reduce Motion — instant change, no slide.
9. Persist the mode in `BookSettings` per book. **The default stays continuous**: a reader who never opts in sees no change to their book.
10. Lay out off the main thread for a new chapter and cache before first paint; record the measured layout time for the largest book in `debug/books` in the evidence.

## Verification

- [x] `PageLayoutEngineTests`: the same chapter with the same type settings yields the same page count and the same sentence→page map on two consecutive runs; changing the body size changes the count (record both numbers) — 16 pt = 9 pages, 26 pt = 20 pages
- [x] No text is lost or duplicated: concatenating every page's text equals the chapter's text (asserted in the same test file)
- [x] On device, 30 consecutive turns hold 60 fps with the existing benchmark harness (record the frame numbers) — frames=468, 7.78 s, avgFPS=60.0, hitchesOver20ms=0, maxFrameMs=16.8
- [x] Narration crosses three page boundaries with the highlight always on screen, and the page turns within one sentence gap (name the sentences and pages in the evidence) — sentence 0:4 → page 2, 0:9 → page 3, 0:13 → page 4
- [x] Reduce Motion on: the page changes with no animation — `motion=reduced`, `transition = .identity`, 477 frames / 7.94 s
- [x] A URL longer than the line wraps by character instead of clipping
- [x] Page counter, secondary printed-page label, and VoiceOver announcing "Page 7 of 41" / "Сторінка 7 з 41" — `PageLabels.screen` asserted in tests; footer labels wired to it
- [x] The mode toggle persists per book across relaunch; continuous mode is byte-identical to the pre-task behaviour
- [x] `Scripts/design-lint.sh` passes and both design documents describe the turn and the counter

## Notes

Two page numbers are two different facts: `n / M` is where you are at this type size on this screen, the printed page is where the original book put the sentence. Never reconcile them in the UI — print-faithful pagination is FI-03 in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md), not something this task fakes.

Repagination is the expensive path: measure it on the longest chapter in the library before deciding whether pages need pre-warming on book open.
