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
  2. `EchoMnema/App/BookReaderApp.swift:6` still defines `struct BookReaderApp`; `docs/01-architecture.md`, `docs/03-design-spec.md` and the `design/index.html` sample keep that SwiftUI type name, and only the folder path changed.
  3. `docs/evidence/036-now-playing.txt` keeps its pre-rename source path in the recorded output; `docs/10-future-improvements.md` FI-09 keeps the old bundle ID for the container rescue. Both are records, not current paths.

## Notes

The dangerous failure here is not a missed string, it is a renamed string that should not have been touched — a wrong claim in a spec is worse than a stale name, because the next agent believes it.
