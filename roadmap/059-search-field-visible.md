# T059 — Make the library search field visible without discovery

| | |
|---|---|
| Phase | P9 — Library and player chrome |
| Depends on | 022 |
| Unblocks | — |
| Status | `todo` |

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

- [ ] On the iPhone 14 (iOS 27.2.1) the field is visible before any tap — cold launch, and after returning from a book
- [ ] On an iOS 17 and an iOS 18 simulator the field is visible and appears exactly once (no duplicated bars)
- [ ] Typing still updates the grid once per debounce: the benchmark output matches the pre-change numbers
- [ ] VoiceOver reaches the field with the prompt "Search title, author, tag, or category"
- [ ] `Scripts/design-lint.sh` passes

## Notes

Do not "fix" this by attaching `.searchable` to the navigation title and hoping — the anchor and the placement both matter. Verify on the physical device: that is the only place the collapse reproduces.
