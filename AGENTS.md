# AGENTS.md

EchoMnema is an iOS 17 SwiftUI app (bundle `com.crazychief.echomnema`) that imports EPUB/TXT/PDF/FB2, narrates on device in English and Ukrainian, and translates on the fly.

## Naming

- Product, Swift module and source root: **EchoMnema**.
- Bundle ID: `com.crazychief.echomnema` (tests: `com.crazychief.echomnema.tests`).
- App sources live in `EchoMnema/`, tests in `EchoMnemaTests/`.
- The old name survives only in git history, in the pre-rename app still installed under the old bundle ID, inside evidence and records written before T066 (verification blocks, measurement tables, merge-gate and deferral notes, the rename task itself, `docs/evidence/`), and in legacy Swift names the build rename left alone (`BookReaderTests.swift`, `BOOKREADER_*` debug hooks, the `com.crazychief.bookreader.*` queue label). The records and symbols are not current product naming.

**This repo is specification-only: no code exists yet.** Work from a roadmap task file, starting at T001.

## Rules that apply to every task

- One `roadmap/NNN-*.md` file is the contract. Read it fully, and finish its dependencies first (`roadmap/TASKS.md`).
- Every new task is an every new branch where all the implementation should land until done. Only then merge the branch into master.
- Done means every **Verification** box is ticked with real output — and, for UI tasks, the **Design contract** is satisfied. "It compiles" is not done.
- Never estimate a model size or `ramClass`; these are measured facts.
- iPhone first: never offer a capability on a device class where it does not measurably fit.
- Every time use `ub-mode` skill — this is your discipline. `caveman` — this his how you talk. `ripwire`-related skills for effective navigation through the project + impact and blast radius analysis. `swiftui-ui-patterns`, `swiftui-pro`, `swiftui`, `swift-concurrency-expert` for Swift related work.
- If you see during execution that you're repeating yourself, your actions, or perform mechanical work which is possible to transfer to a script or a skill, then create a request in `docs/agents/requests.md` file. Keep it structural.
- Test books for use, they are stored in `debug/books` folder (it's gitingnored). Applying them will rely on "battle tested" data and scenarious.

## Build and test

SwiftPM inside Xcode; there is no root `Package.swift`. `xcodebuild` is the only runner (nothing to run until T001):

```sh
xcodebuild -scheme EchoMnema -destination 'generic/platform=iOS Simulator' build
xcodebuild test -only-testing:EchoMnemaTests/<SuiteName>
```

## Git

> **HARD RULE**: UNDER ANY CIRCUMSTANCES DO NOT COMMIT INTO THE MASTER!!!
> Never author commits directly on `master`.
> Integration happens only by fast-forwarding a fully gated feature branch
> (or an explicitly approved merge commit). A merge is the last step, not a
> way to close an unfinished task.

### Branch naming convention

1. Branch should start with `feature/` or `chore/` or `fix/` or `docs/` prefix
2. Then the task number follows `XXX`, without any extras

### Commit message convention

1. Every commit message should start with `[XXX] `, where XXX is a task number
2. No prose
3. Only compressed translation of what have been done/achieved

### Merge gate

The branch merges only after a separate verification pass, and only when:
- all done criteria above are met;
- `git diff master...HEAD --stat` contains only task files;
- `xcodebuild test …` and `Scripts/design-lint.sh` pass on the branch tip;
- no reviewer objection is open.

Never merge in the same turn as the first implementation pass.
Never merge a branch with a known gap, a placeholder destination, or an
unticked verification box. Use `Status: blocked` and name the blocking task.

## Definition of done

A task is done only when:
- Every **Step** is implemented end-to-end on the user-visible path.
- Every **Verification** box is ticked with output from that path — not just a unit test,
  screenshot, or label that proves the surface exists.
- No `shortcut:` marker added by this task remains, unless the user explicitly accepted it.
- The task's **Depends on** list is actually sufficient. If a step needs a later task,
  the task is **blocked**, not done: record the dependency and stop.

## Reviewer feedback

A finding after merge reopens the task: set `Status` back to `doing`, fix it on the
branch, and re-run the merge gate. Do not continue under a “done” label, and do
not merge again until the finding is resolved or the user explicitly waives it.

## Details

| File | Covers |
|---|---|
| [docs/agents/tasks.md](docs/agents/tasks.md) | Task anatomy, ordering, template, done bar |
| [docs/agents/tooling.md](docs/agents/tooling.md) | Xcode/SPM/XCFramework setup, commands, lint |
| [docs/agents/design.md](docs/agents/design.md) | Design contract, tokens, banned patterns |
| [docs/agents/architecture.md](docs/agents/architecture.md) | Cursor ownership, actors, caching invariants |
| [docs/agents/product-and-evidence.md](docs/agents/product-and-evidence.md) | Requirements, measured model facts, scope, doc ownership |
