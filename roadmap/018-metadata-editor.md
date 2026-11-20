# T018 — Add the book detail screen and metadata editor

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | 019, 020 |
| Status | `todo` |

**Objective.** The book detail screen every other surface hangs off, plus correction of title, author, language, encoding override and cover after import.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Book detail* · *Components and states › Fields and selection controls*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/BookDetailView.swift`
- Create: `BookReader/Features/Library/MetadataEditorView.swift`
- Modify: `BookReader/Ingestion/ImportService.swift` (re-extract entry point)

## Steps

1. **Book detail screen** — blueprint `design/index.html` › Product screen blueprints › Book detail: cover under a charcoal scrim → title + author → category / tag / language / voice badges → **exactly one** primary action (no progress → *Listen*; progress → *Continue from N%* primary with *Start over* secondary) → stats (chapters, words, **estimated** listening time, labelled as an estimate) → chapter list → book settings. Renders from persisted records only: opening detail never parses anything.
2. Sheet with `FLXFormField`s: title, author, source language (`FLXPicker` over en/uk/de/fr/es/pl), encoding (`FLXPicker`: Auto, UTF-8, CP1251, CP866, UTF-16), category assignment.
3. Changing the encoding re-runs extraction on the stored source file and rewrites `text.json`; show a confirmation with the resulting sentence count before committing.
4. Changing title regenerates the placeholder cover only if no embedded cover exists.
5. Save = `FLXButton("Save", variant: .primary)`; Cancel = `.secondary`.

## Verification

- [ ] Detail screen opens from persisted data with zero parsing and no spinner
- [ ] Detail shows exactly one filled primary action; the secondary is milk, never `.outline`
- [ ] Editing the title updates the grid without relaunching
- [ ] Switching a CP1251 book from Auto to CP1251 fixes mojibake in the reader
- [ ] Re-extraction preserves reading progress when chapter/sentence counts are unchanged
- [ ] Matches `design/index.html` › Product screen blueprints › Book detail — same order, same states, tonal separation without borders

## Notes

Re-extraction can renumber sentences. If counts differ, reset progress to the start of the same chapter and tell the user — silently keeping a stale sentence index lands them mid-paragraph.
