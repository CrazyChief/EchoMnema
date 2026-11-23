# T060 — Move import into the header as a floating action button

| | |
|---|---|
| Phase | P9 — Library and player chrome |
| Depends on | 017 |
| Unblocks | 061 |
| Status | `todo` |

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

- [ ] Import is reachable with the thumb without scrolling on the 6.1" device
- [ ] Exactly one emerald fill is visible on the Library screen (FAB, or the empty-state CTA — never both)
- [ ] The grid's visible area grows by the removed button's height (screenshot before and after)
- [ ] `design/index.html` and `docs/03-design-spec.md` both document the component, and `Scripts/design-lint.sh` passes
- [ ] The empty state still imports a file successfully

## Notes

A floating button that does not float is just a small button. The glow and the 56 pt circle are what make it read as an affordance over scrolling content.
