# T006 — Install the remaining FLX components

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 005 |
| Unblocks | 008 |
| Status | `done` |

**Objective.** All components named in design-spec §5 exist.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Fields and selection controls* · *Components and states › Lists and chapter rows* · *Components and states › Progress and loading* · *Components and states › Toasts and errors*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/DesignSystem/Components/FLX{List,Item,Search,Picker,Slider,Toggle,Sheet,Empty,ProgressView,TextField,TextEditor,SegmentedControl,Skeleton,Toast}*.swift`

## Steps

1. From `BookReader/`: `npx shadcn@latest add` for each of: `ios-list ios-item ios-search ios-picker ios-slider ios-toggle ios-sheet ios-empty ios-progress-view ios-text-field ios-text-editor ios-segmented-control ios-skeleton ios-toast`.
2. Build after every 3–4 components.
3. Confirm each component's usage example compiles on a scratch screen.

## Verification

- [x] Build succeeds with all 14 present — `xcodebuild -scheme BookReader -destination 'generic/platform=iOS Simulator' build` → BUILD SUCCEEDED; `design-lint: clean`
- [x] `ls BookReader/DesignSystem/Components | wc -l` → 18: this batch's 14 (`FLXList FLXItem FLXSearch FLXPicker FLXSlider FLXToggle FLXSheet FLXEmpty FLXProgressView FLXTextField FLXTextEditor FLXSegmentedControl FLXSkeleton FLXToast`) plus T005's `FLXButton FLXCard FLXBadge FLXTabView`
- [x] Matches `design/index.html` › Components and states › Fields and selection controls — simulator screenshot, same order (search → text field → text editor → picker → slider → toggle → segmented → actions), tonal fills with no strokes: search and text field/editor render on the `input` step, picker on `card` `(27,27,27)`, canvas `(18,18,18)`; slider filled track and toggle on-state sampled `(16,185,129)`; secondary action `(242,237,220)`; segmented shows the three named modes

## Notes

`ios-list`, `ios-search`, `ios-sheet` and `ios-segmented-control` are not registry items: FlexNative ships them as native SwiftUI guidance, the same as `ios-tab-view` in T005. `FLXList`, `FLXSearch`, `FLXSheet` and `FLXSegmentedControl` are therefore thin native wrappers over `List`, `.searchable`, `.sheet` and `.pickerStyle(.segmented)`; the registry supplied the other ten.

`FLXList` applies `FLXWrappingItemTitleStyle` (in `Theme/FLXItem+Ember.swift`) because FlexNative's item title clips at one line, while the reference requires variable-length Ukrainian chapter titles to wrap.

`FLXSearch` and `FLXSheet` pull in more environment plumbing than the rest — install them last in this batch so earlier failures stay isolated.
