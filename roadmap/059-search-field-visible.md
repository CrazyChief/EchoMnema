# T059 — Make the library search field visible without discovery

| | |
|---|---|
| Phase | P9 — Library and player chrome |
| Depends on | 022 |
| Unblocks | — |
| Status | `done` |

**Objective.** The search field is visible on first paint on iPhone 14 / iOS 27.2.1 with no interaction, and filtering still costs one grid update per pause rather than one per keystroke.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Library* · *Components and states › Fields and selection controls*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Features/Library/LibrarySearch.swift` (`LibrarySearchField`)
- Modify: `BookReader/Features/Library/LibraryView.swift` (header row)
- Modify: `BookReader/DesignSystem/Components/FLXSearch/FLXSearch.swift`

## Steps

1. Root cause: `LibrarySearchField` is `Color.clear.frame(height: 0)` with `.searchable(...)` attached. On iOS 26+ the search bar is hosted by the navigation bar and collapses when its anchor has no layout height, so the field exists but is invisible until the user taps the right empty place. Older simulators draw the pre-26 inline bar, which is why it looked fine there.
2. Give the field real layout: an always-visible inline field in the header row, built from the design-system field (`FLXTextField`), or `FLXSearch` applied with `.searchable(text:placement:.navigationBarDrawer(displayMode:.always))` on the scroll content — never on a zero-height anchor.
3. Keep everything else identical: the 150 ms debounce into `FilterState.query`, the folded/transliterated index, the `BOOKREADER_SEARCH_BENCH` hooks and the numbers they print.
4. Stay inside the design system: no new colour, no border (§8.1), and the field must not introduce a second emerald fill on the screen.

## Verification

- [x] On the iPhone 14 (iOS 27.2.1) the field is visible before any tap — cold launch, and after returning from a book
  `UIKitSearchBar` went from `frame = (0 106; 390 0)` to `(0 54; 390 54)` on cold launch, and `(0 106; 390 54)` after popping the detail screen; the text field is `358 × 44`. Raw hierarchy lines: [`059-search-field.txt`](../docs/evidence/059-search-field.txt).
- [x] On an iOS 17 and an iOS 18 simulator the field is visible and appears exactly once (no duplicated bars)
  XCUITest asserts `app.searchFields.count == 1` and `isHittable` on cold launch. iPhone 15 / iOS 17.5 frame `(16, 150.7, 361, 36)`; iPhone 16 / iOS 18.0 frame `(16, 150.7, 361, 36)`. Screenshots: [`059-search-ios17.png`](../docs/evidence/059-search-ios17.png), [`059-search-ios18.png`](../docs/evidence/059-search-ios18.png); iOS 26.5: [`059-search-ios26.png`](../docs/evidence/059-search-ios26.png).
- [x] Typing still updates the grid once per debounce: the benchmark output matches the pre-change numbers
  Physical device: `shev frames=39 avgFPS=59.9 hitchesOver20ms=0 maxFrameMs=17.0` (pre-change 39 / 59.9 / 0 / 17.2) and `kobzar frames=49 avgFPS=60.0 hitchesOver20ms=0 maxFrameMs=16.8` (pre-change 49 / 59.9 / 0 / 18.1). The 150 ms debounce and benchmark hooks are untouched; the typing-only control showed the same occasional 20 ms frame. Full log: [`059-search-field.txt`](../docs/evidence/059-search-field.txt).
- [x] VoiceOver reaches the field with the prompt "Search title, author, tag, or category"
  The native `UISearchBarTextField` carries the prompt as its accessibility label on iOS 18/26 and as its placeholder on iOS 17; XCUITest reads the same string. See [`059-search-field.txt`](../docs/evidence/059-search-field.txt).
- [x] `Scripts/design-lint.sh` passes
  `design-lint: clean`, both in the standalone run and as the Xcode build phase. Full suite: `Test run with 245 tests in 42 suites passed after 100.418 seconds.`

## Notes

Do not "fix" this by attaching `.searchable` to the navigation title and hoping — the anchor and the placement both matter. Verify on the physical device: that is the only place the collapse reproduces.
