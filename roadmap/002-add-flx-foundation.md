# T002 — Add the FlexNative design-system foundation

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 001 |
| Unblocks | 003, 005 |
| Status | `todo` |

**Objective.** `DesignSystem/Tokens` and `DesignSystem/Theme` exist in the app target, unmodified, and the app still builds.

## Files

- Create (via CLI): `BookReader/DesignSystem/Tokens/*` and `BookReader/DesignSystem/Theme/*`

## Steps

1. `cd BookReader` (the folder with the app's Swift files) and run `npx shadcn@latest add @swiftui-flx/foundation`.
2. If Node is unavailable, copy each file from https://swiftui.flexnative.com/docs/installation.md by hand, respecting the paths.
3. If the project was created before Xcode 16, add the new files with File > Add Files to "BookReader". Never edit `project.pbxproj` by hand.
4. Build.

## Verification

- [ ] Build succeeds with `Tokens` and `Theme` present
- [ ] `grep -rn "static let background" BookReader/DesignSystem/Tokens` returns the token definition

## Notes

Run the CLI from inside `BookReader/`, not from the folder holding the `.xcodeproj`, or the files land outside the target.
