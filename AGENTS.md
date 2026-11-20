# AGENTS.md

BookReader is an iOS 17 SwiftUI app (bundle `com.crazychief.bookreader`) that imports EPUB/TXT/PDF/FB2, narrates on device in English and Ukrainian, and translates on the fly.

**This repo is specification-only: no code exists yet.** Work from a roadmap task file, starting at T001.

## Rules that apply to every task

- One `roadmap/NNN-*.md` file is the contract. Read it fully, and finish its dependencies first (`roadmap/TASKS.md`).
- Every new task is an every new branch where all the implementation should land until done. Only then merge the branch into master.
- Done means every **Verification** box is ticked with real output — and, for UI tasks, the **Design contract** is satisfied. "It compiles" is not done.
- Never estimate a model size or `ramClass`; these are measured facts.
- iPhone first: never offer a capability on a device class where it does not measurably fit.
- Every time use `ub-mode` skill — this is your discipline. `caveman` — this his how you talk. `ripwire`-related skills for effective navigation through the project + impact and blast radius analysis. `swiftui-ui-patterns`, `swiftui-pro`, `swiftui`, `swift-concurrency-expert` for Swift related work.
- If you see during execution that you're repeating yourself, your actions, or perform mechanical work which is possible to transfer to a script or a skill, then create a request in `docs/agents/requests.md` file. Keep it structural.

## Build and test

SwiftPM inside Xcode; there is no root `Package.swift`. `xcodebuild` is the only runner (nothing to run until T001):

```sh
xcodebuild -scheme BookReader -destination 'generic/platform=iOS Simulator' build
xcodebuild test -only-testing:BookReaderTests/<SuiteName>
```

## Git

> **HARD RULE**: UNDER ANY CIRCUMSTANCES DO NOT COMMIT INTO THE MASTER!!!

### Branch naming convention

1. Branch should start with `feature/` or `chore/` or `fix/` or `docs/` prefix
2. Then the task number follows `XXX`, without any extras

### Commit message convention

1. Every commit message should start with `[XXX] `, where XXX is a task number
2. No prose
3. Only compressed translation of what have been done/achieved

## Details

| File | Covers |
|---|---|
| [docs/agents/tasks.md](docs/agents/tasks.md) | Task anatomy, ordering, template, done bar |
| [docs/agents/tooling.md](docs/agents/tooling.md) | Xcode/SPM/XCFramework setup, commands, lint |
| [docs/agents/design.md](docs/agents/design.md) | Design contract, tokens, banned patterns |
| [docs/agents/architecture.md](docs/agents/architecture.md) | Cursor ownership, actors, caching invariants |
| [docs/agents/product-and-evidence.md](docs/agents/product-and-evidence.md) | Requirements, measured model facts, scope, doc ownership |
