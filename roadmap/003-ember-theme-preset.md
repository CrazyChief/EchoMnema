# T003 — Create the FLXTheme+Ember preset (charcoal + emerald + milk)

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 002 |
| Unblocks | 004 |
| Status | `todo` |

**Objective.** The whole app renders in the charcoal/emerald/milk palette from docs/03-design-spec.md §1, wired through the theme — no hardcoded colours anywhere.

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

## Notes

`AccentColor` is the only handle the theme has on system-drawn surfaces (alerts, pickers). If it is wrong, those controls will look off-brand while everything else looks right.
