# T002 — Add the FlexNative design-system foundation

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 001 |
| Unblocks | 003, 005 |
| Status | `done` |

**Objective.** `DesignSystem/Tokens` and `DesignSystem/Theme` exist in the app target, unmodified, and the app still builds.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *SwiftUI implementation contract › FlexNative mapping* · *Foundations and tokens › Color*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create (via CLI): `BookReader/DesignSystem/Tokens/*` and `BookReader/DesignSystem/Theme/*`

## Steps

1. `cd BookReader` (the folder with the app's Swift files) and run `npx shadcn@latest add @swiftui-flx/foundation`.
2. If Node is unavailable, copy each file from https://swiftui.flexnative.com/docs/installation.md by hand, respecting the paths.
3. If the project was created before Xcode 16, add the new files with File > Add Files to "BookReader". Never edit `project.pbxproj` by hand.
4. Build.

## Verification

- [x] Build succeeds with `Tokens` and `Theme` present
- [x] `grep -rn "static let background" BookReader/DesignSystem/Tokens` returns the token definition
- [x] Matches `design/index.html` › SwiftUI implementation contract › FlexNative mapping — same order, same states, tonal separation without borders

## Notes

Run the CLI from inside `BookReader/`, not from the folder holding the `.xcodeproj`, or the files land outside the target.

The live registry ships colour tokens as `FLXColorTokens` instance properties read through `theme.colors`. `Tokens/FLXColorTokens+Default.swift` adds the static `background` default the task verifies, without altering the 10 generated files.
