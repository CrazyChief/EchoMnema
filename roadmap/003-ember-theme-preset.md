# T003 — Create the FLXTheme+Ember preset (charcoal + emerald + milk)

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 002 |
| Unblocks | 004 |
| Status | `done` |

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

- [x] App launches on a `#121212` canvas with no white flash — simulator screenshots sample `#121212` at all four corners and centre; `UILaunchScreen` uses the `LaunchBackground` color asset (`#121212`, both slots)
- [x] `grep -rn "Color(" BookReader/Features BookReader/Domain` returns nothing (colours come from the theme) — exit 1, no matches
- [x] A native alert's default button is emerald (AccentColor wired correctly) — `UIAlertController` button sampled `#10B981`; built `Info.plist` carries `NSAccentColorName = AccentColor`; `UIColor(named: "AccentColor")` resolves `#10B981` in both appearance slots
- [x] Matches `design/index.html` › Foundations and tokens › Color — same order, same states, tonal separation without borders — `FLXThemeEmberTests` asserts every theme token against the table hex in both slots

## Notes

`AccentColor` is the only handle the theme has on system-drawn surfaces (alerts, pickers). If it is wrong, those controls will look off-brand while everything else looks right.

`UIColor.tintColor` does not reach `UIAlertController` buttons on iOS 17.5 on its own; `BookReaderApp.init` sets `UIView.appearance().tintColor` from the asset so alerts and pickers pick it up. Both appearance slots in the asset are identical charcoal/emerald, and `UIUserInterfaceStyle = Dark` keeps a light system surface unreachable.

`warning` (`#FFB648`) and `emeraldDim` (`#0C8A61`) from the reference table have no slot in FlexNative's generated `FLXColorTokens`; they arrive with the components that need them rather than by editing the generated registry here.
