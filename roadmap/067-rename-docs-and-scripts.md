# T067 — Sweep the new name through docs, roadmap and scripts

| | |
|---|---|
| Phase | P11 — Identity |
| Depends on | 066 |
| Unblocks | — |
| Status | `done` |

**Objective.** Every document, task file and script names EchoMnema and its current paths; the only surviving occurrences of the old name are inside frozen historical evidence, and each of those is declared.

## Files

- Modify: `README.md`, `AGENTS.md`
- Modify: `docs/*.md` (00, 01, 02, 03, 05, 06, 07, 10 and the pending 08/09)
- Modify: `roadmap/*.md` (65 task files + `TASKS.md`)
- Modify: `design/index.html` (brand line)
- Modify: `Scripts/train-voice/README.md` (scheme and `-only-testing` target)
- Rename: `EchoMnema/App/BookReaderApp.swift` → `EchoMnema/App/EchoMnemaApp.swift`; `struct BookReaderApp` → `struct EchoMnemaApp`
- Modify: debug hooks `BOOKREADER_*` → `ECHOMNEMA_*`, the Llama queue label, harness comments, and `EchoMnemaTests/BookReaderTests.swift` → `EchoMnemaAppTests.swift`

## Steps

1. Replace in prose, not by brute force. A blind `sed` over 447 files renames the project *and* unrelated words — upstream repo names, Apple API names, quotes from other projects. Drive it from an explicit list, then read the diff.
2. Fix the document titles first, since they set the tone for everything else: `README.md` still opens with the old lowercase project name, and `AGENTS.md` opens with the old product name and bundle ID. Both must state the new name and `com.crazychief.echomnema`.
3. Paths: the old absolute project path → `~/Projects/EchoMnema`; relative source paths under the old source folder in task files → `EchoMnema/…`; the old project and scheme names in `Scripts/train-voice/README.md` → the new project and scheme.
4. Add a short **Naming** block to `AGENTS.md`: product and module EchoMnema, bundle ID `com.crazychief.echomnema`, source root `EchoMnema/`, tests `EchoMnemaTests/`; the old name survives only in git history and in the pre-rename app still installed under the old bundle ID.
5. Do **not** rewrite closed tasks' evidence. A quote in 053 that names the old `.app`, or a measurement labelled with the old build, is a record of what happened — editing it falsifies the evidence. Instead add one line to `TASKS.md`: evidence recorded before 066 uses the old name and the old bundle ID.
6. Keep task ids, titles and filenames stable. Renaming task files breaks git history, the owner's execution order and the dependency table for no benefit.
7. `design/index.html` carries the app name in one place (the brand line around line 642); update it and leave the rest of the reference untouched — 069 adds the Brand section.

## Verification

- [x] `grep -rn "Projects/book[_]reader" . --exclude-dir=.git --exclude-dir=debug` → no matches
  `grep` exits 1 with no output. The task file writes the pattern with a character class so the command does not match its own text.
- [x] `grep -rlnE "\bBook[R]eader\b" docs roadmap design README.md AGENTS.md Scripts` → only files listed in the evidence as frozen historical records
  46 files: `docs/evidence/` (33), the closed verification blocks in `roadmap/001, 002, 003, 005, 006, 007, 017, 018, 029`, `roadmap/048` (deferral note), `roadmap/053` (merge-gate note), `roadmap/066` (the rename record), and the pre-rename Run row in `docs/05`. The **Naming** line in `TASKS.md` declares them.
- [x] `README.md` and `AGENTS.md` both open with EchoMnema and state `com.crazychief.echomnema`
  `README.md:1: # EchoMnema — specification`; `AGENTS.md:3: EchoMnema is an iOS 17 SwiftUI app (bundle \`com.crazychief.echomnema\`) …`; `AGENTS.md` carries the Naming block.
- [x] `grep -n "scheme" Scripts/train-voice/README.md` shows `EchoMnema`; `Scripts/design-lint.sh` points at `$root/EchoMnema` and passes
  `189:xcodebuild test-without-building -scheme EchoMnema \`; `6:app="$root/EchoMnema"`; `bash Scripts/design-lint.sh` → `design-lint: clean`, exit 0.
- [x] The diff was read, not just applied: no upstream project, Apple API or third-party name was renamed (list three spots checked)
  1. `roadmap/012`, `033`, `040`: `ZIPFoundation`, `sherpa-onnx` and `llama.swift` are unchanged.
  2. `EchoMnema/App/EchoMnemaApp.swift:6` now defines `struct EchoMnemaApp`; `docs/01-architecture.md`, `docs/03-design-spec.md` and the `design/index.html` sample name the same type, so the design sample matches the real Swift entry point.
  3. `docs/evidence/036-now-playing.txt` keeps its pre-rename source path in the recorded output; the old bundle ID is also kept in the frozen roadmap/evidence records and in `docs/10` only as “pre-rename bundle”. The live docs and code name EchoMnema.

- [x] `grep -rIn -i -E "bookreader|book_reader" . --exclude-dir=.git --exclude-dir=debug --exclude-dir=evidence --exclude-dir=roadmap` → no matches
  The sweep also renamed the debug environment hooks to `ECHOMNEMA_*`, the Llama queue label to `com.crazychief.echomnema.llama`, the app-target test file to `EchoMnemaAppTests.swift`, and the bake-off/performance harness comments to the current scheme.

### Merge gate (2026-11-26, branch tip)

- `xcodebuild test -scheme EchoMnema -destination 'platform=iOS Simulator,id=1909DB7A-…'` → `Test run with 289 tests in 49 suites passed` and `** TEST SUCCEEDED **` (150.013 s, then 150.272 s on the docs-final tip, then 148.832 s after the code sweep).
- `bash Scripts/design-lint.sh` → `design-lint: clean` (exit 0).
- Diff scope: docs, roadmap, `README.md`, `AGENTS.md`, `design/index.html`, `Scripts/train-voice/README.md`, plus the `BookReaderApp` → `EchoMnemaApp` type/file rename and the `BOOKREADER_*` → `ECHOMNEMA_*` debug-hook rename in app and test sources. No third-party, upstream or Apple API name was touched.
- The two reviewer findings — missing test evidence and the stale `BookReaderApp` design sample — are resolved: the Swift type is renamed and the docs name it, and the suite passed on the tip.


## Notes

The dangerous failure here is not a missed string, it is a renamed string that should not have been touched — a wrong claim in a spec is worse than a stale name, because the next agent believes it.
