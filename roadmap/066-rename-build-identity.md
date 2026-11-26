# T066 — Rename the build identity to EchoMnema and change the bundle ID

| | |
|---|---|
| Phase | P11 — Identity |
| Depends on | 001 |
| Unblocks | — |
| Status | `done` |

**Objective.** The project, targets, product, Swift module, source folders and bundle identifiers are EchoMnema / com.crazychief.echomnema; the app builds, the whole test suite passes, and it installs on the phone as EchoMnema with a fresh, empty container.

## Files

- Rename: `BookReader.xcodeproj` → `EchoMnema.xcodeproj`
- Rename: `BookReader/` → `EchoMnema/`, `BookReaderTests/` → `EchoMnemaTests/`
- Rename: `EchoMnema/Support/BookReader-Bridging-Header.h` → `EchoMnema-Bridging-Header.h`
- Rename: `EchoMnema.xcodeproj/xcshareddata/xcschemes/BookReader.xcscheme` → `EchoMnema.xcscheme`
- Modify: `EchoMnema.xcodeproj/project.pbxproj` (product, targets, bundle IDs, TEST_HOST, INFOPLIST_FILE, HEADER_SEARCH_PATHS, SWIFT_OBJC_BRIDGING_HEADER, .app file reference)
- Modify: `EchoMnema/Resources/Info.plist` (`CFBundleDisplayName`)
- Modify: every `@testable import BookReader` (54 files)
- Modify: `EchoMnemaTests/ModelDownloaderTests.swift` (repo path string)
- Modify: `EchoMnema/Features/Settings/SettingsView.swift` (About line)
- Modify: `Scripts/design-lint.sh` (`app="$root/BookReader"`) — only this line; the full sweep is 067

## Steps

1. Move first, edit second. `git mv` the folders, the project bundle, the bridging header and the scheme so history follows, then fix the project file. Editing `pbxproj` paths before the folders exist buries the real error under "build input file cannot be found".
2. Bundle identifiers: `com.crazychief.echomnema` for the app and `com.crazychief.echomnema.tests` for the test bundle. This registers a **new app ID** on the free account (ten-app-ID limit) and it is a new container — see step 8.
3. The six settings that break silently if missed, all in `project.pbxproj`: `PRODUCT_NAME = EchoMnema` · `TEST_HOST = "$(BUILT_PRODUCTS_DIR)/EchoMnema.app/EchoMnema"` (both configurations) · `INFOPLIST_FILE = EchoMnema/Resources/Info.plist` · `HEADER_SEARCH_PATHS = "$(SRCROOT)/EchoMnema/Speech/ONNX/include"` · `SWIFT_OBJC_BRIDGING_HEADER = "EchoMnema/Support/EchoMnema-Bridging-Header.h"` · the `PBXFileReference` for the product with `path = EchoMnema.app`.
4. Rename the bridging header file itself, not just the setting — the ONNX C interop loses its headers otherwise, and the failure reads as a Swift compile error in an unrelated file.
5. Fix the scheme's contents, not just its filename: `BuildableName = "EchoMnema.app"`, `BlueprintName = "EchoMnema"`, `ReferencedContainer = "container:EchoMnema.xcodeproj"`. A stale scheme name leaves Xcode building fine while every `xcodebuild -scheme …` script fails.
6. Replace `@testable import BookReader` in all 54 test files and the repo-relative path string in `ModelDownloaderTests.swift` (`EchoMnema/Resources/models.json`). Then delete stale build products (`debug/build`, this project's DerivedData) — a cached `BookReader.app` can be installed instead of the new product.
7. `CFBundleDisplayName` → `EchoMnema` in `EchoMnema/Resources/Info.plist`; leave `CFBundleName = $(PRODUCT_NAME)`. Update the About line in `SettingsView.swift` to `"EchoMnema · on-device narration and translation"`.
8. **Data consequence, by owner decision 2026-11-24:** a new bundle ID means a new container. Imported books, reading positions, downloaded models (~1 GB) and the audio cache do **not** carry over. The old app stays on the phone until this build is verified — do not delete it before then.
9. **Optional rescue, only if the owner asks:** the old container is reachable through Xcode → Window → Devices → Download Container. Copying `Application Support/Models` and `Application Support/Audio` into the new container avoids the ~1 GB re-download; copying `default.store` restores the library only if the schema is still identical. Record whether it worked, and never present it as guaranteed.
10. Leave the ONNX runtime binaries and their symbols untouched — rename only paths that contain the project name.

## Verification

- [x] `xcodebuild -project EchoMnema.xcodeproj -scheme EchoMnema build` succeeds at the iOS 17 deployment target (paste the tail of the log)
  `IPHONEOS_DEPLOYMENT_TARGET = 17.0` (both configurations). Simulator (`generic/platform=iOS Simulator`) and device (`platform=iOS,id=3BA5A80F…`, `DEVELOPMENT_TEAM=<redacted-team-id> CODE_SIGN_STYLE=Automatic`) both end with `** BUILD SUCCEEDED **`.
- [x] `xcodebuild test -scheme EchoMnema` runs the full suite; the pass count is ≥ the pre-rename count, including the ONNX and downloader tests (record both numbers)
  Pre-rename `master` worktree: `Test run with 289 tests in 49 suites passed after 143.980 seconds.` Post-rename: `Test run with 289 tests in 49 suites passed after 150.363 seconds.` `Model downloader`, `Piper engine` and `Supertonic engine` suites all `passed`.
- [x] `grep -rn "@testable import BookReader" EchoMnemaTests` → no matches; `grep -rn "bookreader" EchoMnema.xcodeproj` → only the two new identifiers
  Both greps exit 1 (no matches). `PRODUCT_BUNDLE_IDENTIFIER = com.crazychief.echomnema` and `com.crazychief.echomnema.tests` only.
- [x] Built product on disk is `EchoMnema.app`, and its `Info.plist` reports `CFBundleDisplayName = EchoMnema` and `CFBundleIdentifier = com.crazychief.echomnema`
  `.../Debug-iphonesimulator/EchoMnema.app/Info.plist`: `CFBundleDisplayName=EchoMnema`, `CFBundleIdentifier=com.crazychief.echomnema`, `CFBundleExecutable=EchoMnema`.
- [x] It installs on the iPhone 14 as “EchoMnema”, launches, imports one PDF from `debug/books`, and narrates a sentence (the container starts empty — that is expected, not a bug)
  `devicectl` lists the fresh install as `EchoMnema / com.crazychief.echomnema`. Container was empty; copied `The Lean Startup - Erick Ries.pdf` into `Documents` and launched with `BOOKREADER_IMPORT_FILES` → `Library/Application Support/Books/375695E8-…/text.json` (968 KB). Narration with a seeded Supertonic model (`BOOKREADER_SUPERTONIC_MODEL_ROOT`, test seeding only — no old library or user models copied): `Library/Application Support/Audio/375695E8-…/` holds 7 WAVs; the largest is `18.236708 sec`, `24000 Hz`, `1 ch`, `Int16` (`afinfo`). Old `BookReader` app and container left untouched.
- [x] The design-lint build phase still runs and passes after `Scripts/design-lint.sh` points at the new folder
  Build log: `design-lint: clean`. Standalone `bash Scripts/design-lint.sh` → `design-lint: clean` (exit 0).`debug/build` and the `BookReader-*` DerivedData folders were deleted before installing.

## Notes

This task is build identity only — documentation, scripts and prose live in 067, the icon in 069. Every rename here is mechanical and verifiable by building; none of it should be done "by inspection" in Xcode's UI, because the project file is the source of truth and the UI hides the settings that bite.
