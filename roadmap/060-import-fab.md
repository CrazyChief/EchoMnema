# T060 — Move import into the header as a floating action button

| | |
|---|---|
| Phase | P9 — Library and player chrome |
| Depends on | 017 |
| Unblocks | 061 |
| Status | `done` |

**Objective.** Import is a floating circular button in the Library header row — reachable one-handed — and the bottom slot it used to occupy is free for the player bar (task 061).

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Library* · *Product and experience principles › One obvious next action* · *Components and states › Buttons*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Features/Library/LibraryView.swift` (header row; remove the bottom `ImportButton`)
- Modify: `BookReader/Features/Library/ImportButton.swift` (FAB form)
- Modify: `design/index.html` (new component: floating action button)
- Modify: `docs/03-design-spec.md` (component + the one-fill-per-screen consequence)

## Steps

1. FAB: 56 pt circle, `accent` fill, black glyph (`square.and.arrow.down`), `.glow` shadow, trailing in the row that carries the "Library" title, 44 pt minimum hit area, `accessibilityLabel("Import books")`.
2. The one-fill-per-screen rule still holds: the FAB **is** this screen's emerald fill, so while it is visible the empty-state call to action drops to `.secondary` (milk on charcoal). Never two filled emeralds.
3. Add the component to `design/index.html` under *Components and states*, and mirror it in `docs/03-design-spec.md` using the values already measured there — do not invent a new contrast ratio.
4. Delete the bottom `ImportButton` and its `padding(.bottom, FLXSpacing.xl)`; the grid gains that space. The empty-state path must still work when the FAB is the only affordance.
5. Do not move it into a toolbar item: it must stay a floating element with the glow, not a bar button.

## Verification

- [x] Import is reachable with the thumb without scrolling on the 6.1" device
  iPhone 16 / iOS 18.0 (1179 × 2556, 6.1"): the 56 pt FAB sits at the trailing edge of the "Library" title row on first paint without scrolling, and a single tap at its centre opened the system document picker ([`060-picker.png`](../docs/evidence/060-picker.png)). Screenshots: [`060-after.png`](../docs/evidence/060-after.png), [`060-empty.png`](../docs/evidence/060-empty.png); iOS 26.5 cross-check: [`060-title-ios26.png`](../docs/evidence/060-title-ios26.png). It is a content row, not a toolbar item.
- [x] Exactly one emerald fill is visible on the Library screen (FAB, or the empty-state CTA — never both)
  With books: the FAB is the only filled emerald; Filters stays milk ([`060-after.png`](../docs/evidence/060-after.png)). Empty: the FAB stays emerald and the import CTA is `.secondary` milk ([`060-empty.png`](../docs/evidence/060-empty.png)) — never two filled emeralds.
- [x] The grid's visible area grows by the removed button's height (screenshot before and after)
  Before: the bottom `Import books` button plus `.padding(.bottom, FLXSpacing.xl)` sits above the tab bar ([`060-before.png`](../docs/evidence/060-before.png)). After: the button is gone and the third grid row now reaches the tab bar ([`060-after.png`](../docs/evidence/060-after.png)).
- [x] `design/index.html` and `docs/03-design-spec.md` both document the component, and `Scripts/design-lint.sh` passes
  `design/index.html`: new *Components and states › Floating action button* article + Library blueprint. `docs/03-design-spec.md`: §2.4 glow, §3.1 mapping, §4 component, §5.1 blueprint. `Scripts/design-lint.sh` prints `design-lint: clean`.
- [x] The empty state still imports a file successfully
  Tapped the FAB → picker → *On My iPhone* → `060-import` → *Open*; the app showed `Import complete / One book added.` and the tile appeared ([`060-empty-imported.png`](../docs/evidence/060-empty-imported.png)).

Full suite on the branch tip: `Test run with 245 tests in 42 suites passed after 103.927 seconds.`

## Notes

A floating button that does not float is just a small button. The glow and the 56 pt circle are what make it read as an affordance over scrolling content.

**Token correction.** The step says `accent` fill, but the Ember `accent` token is `#12291F`, a selected-row surface; black on it is unreadable and it is not an emerald fill. The FAB uses `primary` `#10B981` + `primaryForeground` `#000000` (the measured 8.28:1 pair) so it is the screen's one emerald fill as step 2 requires.
