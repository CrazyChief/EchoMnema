# T001 — Create the Xcode project and folder skeleton

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | — |
| Unblocks | 002, 007 |
| Status | `done` |

**Objective.** A single iOS app target with the folder structure from docs/01-architecture.md, under git, building clean for the iOS 17 simulator.

## Files

- Create: `BookReader.xcodeproj`
- Create: `BookReader/{App,Domain,Ingestion,Speech,Translation,Models,Features,DesignSystem,Resources}`
- Create: `.gitignore`

## Steps

1. New iOS App, SwiftUI, SwiftData, product name `BookReader`, bundle id `com.crazychief.bookreader`, deployment target iOS 17.0.
2. Create the folders above inside `BookReader/`; Xcode 16+ uses synchronized folders so files appear automatically.
3. Add `UIBackgroundModes = [audio]` to the Info tab (needed by task 036).
4. `git init && git add -A && git commit -m 'chore: project skeleton'`.
5. `.gitignore`: `xcuserdata/`, `DerivedData/`, `.DS_Store`, `*.xcuserstate`.

## Verification

- [x] `xcodebuild -scheme BookReader -destination 'generic/platform=iOS Simulator' build` → BUILD SUCCEEDED
- [x] `git status` clean after the first commit

## Notes

Do NOT add the 'Increased Memory Limit' entitlement here — availability under a free Apple Account is unverified; that decision belongs to task 053.
