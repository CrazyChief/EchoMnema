# T067 — Sweep the new name through docs, roadmap and scripts

| | |
|---|---|
| Phase | P11 — Identity |
| Depends on | 066 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Every document, task file and script names EchoMnema and its current paths; the only surviving occurrences of the old name are inside frozen historical evidence, and each of those is declared.

## Files

- Modify: `README.md`, `AGENTS.md`
- Modify: `docs/*.md` (00, 01, 02, 03, 05, 06, 07, 10 and the pending 08/09)
- Modify: `roadmap/*.md` (65 task files + `TASKS.md`)
- Modify: `design/index.html` (brand line)
- Modify: `Scripts/train-voice/README.md` (scheme and `-only-testing` target)

## Steps

1. Replace in prose, not by brute force. A blind `sed` over 447 files renames the project *and* unrelated words — upstream repo names, Apple API names, quotes from other projects. Drive it from an explicit list, then read the diff.
2. Fix the document titles first, since they set the tone for everything else: `README.md` still opens with `# book_reader — specification`, and `AGENTS.md` opens with `BookReader is an iOS 17 SwiftUI app (bundle com.crazychief.bookreader)`. Both must state the new name and the new bundle ID.
3. Paths: `~/Projects/book_reader` → `~/Projects/EchoMnema`; relative `BookReader/…` source paths in task files → `EchoMnema/…`; `BookReader.xcodeproj`/`-scheme BookReader` in `Scripts/train-voice/README.md` → the new project and scheme.
4. Add a short **Naming** block to `AGENTS.md`: product and module EchoMnema, bundle ID `com.crazychief.echomnema`, source root `EchoMnema/`, tests `EchoMnemaTests/`; the old name survives only in git history and in the pre-rename app still installed under the old bundle ID.
5. Do **not** rewrite closed tasks' evidence. A quote in 053 that says `BookReader.app`, or a measurement labelled with the old build, is a record of what happened — editing it falsifies the evidence. Instead add one line to `TASKS.md`: evidence recorded before 066 uses the old name and the old bundle ID.
6. Keep task ids, titles and filenames stable. Renaming task files breaks git history, the owner's execution order and the dependency table for no benefit.
7. `design/index.html` carries the app name in one place (the brand line around line 642); update it and leave the rest of the reference untouched — 069 adds the Brand section.

## Verification

- [ ] `grep -rn "Projects/book_reader" . --exclude-dir=.git --exclude-dir=debug` → no matches
- [ ] `grep -rln "\bBookReader\b" docs roadmap design README.md AGENTS.md Scripts` → only files listed in the evidence as frozen historical records
- [ ] `README.md` and `AGENTS.md` both open with EchoMnema and state `com.crazychief.echomnema`
- [ ] `grep -n "scheme" Scripts/train-voice/README.md` shows `EchoMnema`; `Scripts/design-lint.sh` points at `$root/EchoMnema` and passes
- [ ] The diff was read, not just applied: no upstream project, Apple API or third-party name was renamed (list three spots checked)

## Notes

The dangerous failure here is not a missed string, it is a renamed string that should not have been touched — a wrong claim in a spec is worse than a stale name, because the next agent believes it.
