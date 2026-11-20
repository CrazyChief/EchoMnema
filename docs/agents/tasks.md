# Tasks and done criteria

Parent: [AGENTS.md](../../AGENTS.md)

- The repo is a specification: one task per file under `roadmap/`, all currently `todo`. No app code exists yet.
- A task is sized for one work session and is meant to be completable from its own file, without extra context.
- Read the whole file before editing: metadata table (`Depends on` / `Unblocks`), Objective, Files, Steps, Verification, Notes.
- Check dependency order in [roadmap/TASKS.md](../../roadmap/TASKS.md). The critical path and the "if you only do five tasks" slice (`001 → 002 → 003 → 017 → 033`) are there.
- A task is done when every Verification box is ticked with real command output and, for UI tasks, the Design contract is met. `TASKS.md` states this rule too.
- When adding or editing a task, use the existing template: metadata table, objective, design contract (UI tasks), files, numbered steps, verification checkboxes, notes.
- Amend the owning task rather than adding a new one; task numbers are referenced by dependencies.
