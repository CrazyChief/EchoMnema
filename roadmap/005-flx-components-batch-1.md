# T005 — Install FLX components: button, card, badge, tab view

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 002 |
| Unblocks | 006, 008 |
| Status | `done` |

**Objective.** The four components that carry the brand are available in the app target.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *SwiftUI implementation contract › FlexNative mapping* · *Components and states › Buttons* · *Components and states › Badges and filter chips*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/DesignSystem/Components/FLX{Button,Card,Badge,TabView}*.swift`

## Steps

1. From `BookReader/`: `npx shadcn@latest add @swiftui-flx/ios-button @swiftui-flx/ios-card @swiftui-flx/ios-badge @swiftui-flx/ios-tab-view` (add one at a time if the CLI rejects the batch).
2. Build after each component so a failure is attributable.
3. Add a scratch screen (not shipped) showing every button variant to confirm `.primary` is emerald with a black label and `.outline` draws a hairline.

## Verification

- [x] Build succeeds — `xcodebuild -scheme BookReader -destination 'generic/platform=iOS Simulator' build` → BUILD SUCCEEDED; `design-lint: clean`
- [x] `.primary` renders `#10B981` with black text; `.secondary` renders `#F2EDDC` with black text — simulator screenshot sampled: primary fill `(16,185,129)` with `(0,0,0)` glyphs; secondary fill `(242,237,220)` with `(0,0,0)` glyphs
- [x] `.outline` visually shows its stroke — confirming why design-spec §2 bans it — outline button on a card (`#1B1B1B`) sampled 1409 pixels of `(18,18,18)` stroke; on the canvas the same stroke is invisible
- [x] Matches `design/index.html` › SwiftUI implementation contract › FlexNative mapping — same order, same states, tonal separation without borders — screenshot shows primary → secondary → ghost → link → destructive, card `#1B1B1B` with no visible stroke, badges emerald/milk with text, root tabs emerald-tinted. `@swiftui-flx/ios-tab-view` is not a registry item: FlexNative ships Tab View as native SwiftUI guidance, so `FLXTabView` is a thin native `TabView` wrapper (verified rendering the 3-tab scratch root).

## Notes

Never edit these component files. Every brand change belongs in `FLXTheme+Ember`, or it will be lost on the next CLI update.
