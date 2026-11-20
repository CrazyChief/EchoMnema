# AGENTS.md

BookReader is an iOS 17 SwiftUI app (bundle `com.crazychief.bookreader`) that imports EPUB/TXT/PDF/FB2, narrates on device in English and Ukrainian, and translates on the fly.

**This repo is specification-only: no code exists yet.** Work from a roadmap task file, starting at T001.

## Rules that apply to every task

- One `roadmap/NNN-*.md` file is the contract. Read it fully, and finish its dependencies first (`roadmap/TASKS.md`).
- Done means every **Verification** box is ticked with real output — and, for UI tasks, the **Design contract** is satisfied. "It compiles" is not done.
- Never estimate a model size or `ramClass`; these are measured facts.
- iPhone first: never offer a capability on a device class where it does not measurably fit.

## Build and test

SwiftPM inside Xcode; there is no root `Package.swift`. `xcodebuild` is the only runner (nothing to run until T001):

```sh
xcodebuild -scheme BookReader -destination 'generic/platform=iOS Simulator' build
xcodebuild test -only-testing:BookReaderTests/<SuiteName>
```

## Details

| File | Covers |
|---|---|
| [docs/agents/tasks.md](docs/agents/tasks.md) | Task anatomy, ordering, template, done bar |
| [docs/agents/tooling.md](docs/agents/tooling.md) | Xcode/SPM/XCFramework setup, commands, lint |
| [docs/agents/design.md](docs/agents/design.md) | Design contract, tokens, banned patterns |
| [docs/agents/architecture.md](docs/agents/architecture.md) | Cursor ownership, actors, caching invariants |
| [docs/agents/product-and-evidence.md](docs/agents/product-and-evidence.md) | Requirements, measured model facts, scope, doc ownership |
