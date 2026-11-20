# T003 — Create the FLXTheme+Ember preset (charcoal + emerald + milk)

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 002 |
| Unblocks | 004 |
| Status | `todo` |

**Objective.** The whole app renders in the charcoal/emerald/milk palette from docs/03-design-spec.md §1, wired through the theme — no hardcoded colours anywhere.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Foundations and tokens › Color* · *Foundations and tokens › Typography* · *Content, localization, accessibility › Accessibility contract*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/DesignSystem/Theme/Presets/FLXTheme+Ember.swift`
- Modify: `BookReader/DesignSystem/Theme/FLXThemeEnvironment.swift` (default value)
- Modify: `BookReader/Resources/Assets.xcassets/AccentColor`

## Steps

1. Copy `FLXTheme+Default.swift` → `FLXTheme+Ember.swift`, rename the static let to `ember`.
2. Set every colour token to the value in design-spec §1. Both light and dark slots get the charcoal values (light mode is intentionally out of scope).
3. Set `border = #121212` (== background) — this is what makes borders invisible app-wide.
4. Set `radius: FLXRadiusScale(base: 16)`.
5. In `FLXThemeEnvironment.swift` set `static let defaultValue: FLXTheme = .ember`.
6. Set the asset `AccentColor` to `#10B981`.

## Verification

- [ ] App launches on a `#121212` canvas with no white flash
- [ ] `grep -rn "Color(" BookReader/Features BookReader/Domain` returns nothing (colours come from the theme)
- [ ] A native alert's default button is emerald (AccentColor wired correctly)
- [ ] Matches `design/index.html` › Foundations and tokens › Color — same order, same states, tonal separation without borders

## Notes

`AccentColor` is the only handle the theme has on system-drawn surfaces (alerts, pickers). If it is wrong, those controls will look off-brand while everything else looks right.
