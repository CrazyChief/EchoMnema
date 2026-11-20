# Tooling: Xcode, dependencies, commands

Parent: [AGENTS.md](../../AGENTS.md)

## Project

- iOS 17.0, SwiftUI + SwiftData, product `BookReader`, bundle id `com.crazychief.bookreader` (T001).
- Xcode 16+ synchronized folders: create files in `BookReader/` and they join the target. Never hand-edit `project.pbxproj`; use File > Add Files when needed.
- `UIBackgroundModes = [audio]` belongs in Info from T001 (used by T036).
- `.gitignore` from T001: `xcuserdata/`, `DerivedData/`, `.DS_Store`, `*.xcuserstate`.

## Dependencies

- SwiftPM, resolved inside Xcode; there is no root `Package.swift`.
- SPM: `ZIPFoundation` (T012) and `llama.swift` (T040). Nothing else.
- sherpa-onnx: add the built **XCFramework** directly to the target — SPM cannot resolve it here (T033).

## Commands

Nothing builds until T001 creates the project.

```sh
xcodebuild -scheme BookReader -destination 'generic/platform=iOS Simulator' build
xcodebuild test -only-testing:BookReaderTests/<SuiteName>
npx shadcn@latest add @swiftui-flx/foundation   # run inside BookReader/
Scripts/design-lint.sh                           # from T004; also the first Run Script build phase
```

- Run the FlexNative CLI from inside `BookReader/`, not from the folder holding `BookReader.xcodeproj`, or files land outside the target (T002).
- Design lint fails the build on its banned patterns; see [design.md](design.md).
- Do not add the "Increased Memory Limit" entitlement in T001; that decision belongs to T053.
