# T018 — Add the book detail screen and metadata editor

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | 019, 020 |
| Status | `done` |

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

- [x] Detail screen opens from persisted data with zero parsing and no spinner
  Simulator iPhone 15 / iOS 17.5: tapping a grid tile pushes the detail immediately — no spinner, no import work. The view reads only `Book.title/author/categories/tags/sourceLanguage`, `Book.chapters`, `wordCount` and `progress`: `grep -nE "text\.json|Data\(contentsOf|TxtImporter|ImportService|JSONDecoder" BookReader/Features/Library/BookDetailView.swift` → none. The cover is downsampled off-main through `ThumbnailCache` (1200 px). Evidence: [`018-detail.png`](../docs/evidence/018-detail.png).
- [x] Detail shows exactly one filled primary action; the secondary is milk, never `.outline`
  `grep -n 'FLXButton(' BookReader/Features/Library/BookDetailView.swift` → three call sites: *Continue from N%* / *Listen* (default `.primary`) and *Start over* (`.secondary`); only one primary branch renders per state. `grep -n outline` in both new views → none. No progress: *Listen* ([`018-detail.png`](../docs/evidence/018-detail.png)); progress: *Continue from 25%* emerald + *Start over* on milk ([`018-continue-state.png`](../docs/evidence/018-continue-state.png)).
- [x] Editing the title updates the grid without relaunching
  Renamed the seeded CP1251 TXT to «Стара книжка», saved, went back: the same tile now shows «Стара книжка», placeholder initials `SK` → `СК`, and the in-cover title, with no relaunch ([`018-grid-updated.png`](../docs/evidence/018-grid-updated.png)). `BookMetadataTests.titleEditPersistsAndKeepsEmbeddedCover` re-fetches through a fresh `ModelContext` and asserts the title persisted, `updatedAt` moved, `coverPath` survived; the sheet and flow are in [`018-metadata-sheet.png`](../docs/evidence/018-metadata-sheet.png).
- [x] Switching a CP1251 book from Auto to CP1251 fixes mojibake in the reader
  `xcodebuild test … -only-testing:BookReaderTests/BookMetadataTests` → `T018 before (wrong CP866): ╧Ёшт│Є, ёт│Єх! …` → `T018 after (CP1251): Привіт, світе! Це українська книжка. …`. Re-extraction rewrites the canonical `text.json` that the T025 reader renders; the reader itself lands in T025. The chosen override persists (`sqlite3 … "SELECT ZTITLE, ZENCODINGOVERRIDE FROM ZBOOK"` → `staryi-knyzhka|cp1251`) and the reopened sheet shows CP1251. Before writing, the sheet shows the resulting count ([`018-reextract-confirm.png`](../docs/evidence/018-reextract-confirm.png): `4 sentences across 1 chapter`).
- [x] Re-extraction preserves reading progress when chapter/sentence counts are unchanged
  `T018 progress kept: chapter 0, sentence 1` — identical per-chapter sentence counts keep the stored index. When counts differ, `T018 progress reset: true -> chapter 0, sentence 0`: the same chapter is kept, the sentence index restarts, and an alert names the restart (never a stale index mid-paragraph). The UI run re-extracted the 4-sentence book and kept 1 chapter / 4 sentences / 10 words ([`018-detail-sections.png`](../docs/evidence/018-detail-sections.png)).
- [x] Matches `design/index.html` › Product screen blueprints › Book detail — same order, same states, tonal separation without borders
  Order matches: cover under charcoal scrim → title and author → category/tag/language/voice badges → one primary action → stats (chapters, words, *estimated listening time* labelled as an estimate) → chapters → book settings. Tokens only; no strokes or shadows added in feature code; `Scripts/design-lint.sh` → `design-lint: clean`; `xcodebuild … build` → `BUILD SUCCEEDED`. Screenshots: [`018-detail.png`](../docs/evidence/018-detail.png), [`018-detail-sections.png`](../docs/evidence/018-detail-sections.png), [`018-metadata-sheet.png`](../docs/evidence/018-metadata-sheet.png), [`018-reextract-confirm.png`](../docs/evidence/018-reextract-confirm.png).
  Full suite: `xcodebuild test` → 68 tests in 12 suites passed, `TEST SUCCEEDED` (7 new in `BookMetadataTests`).

## Notes

`Book.encodingOverride` stores the `SourceEncoding` case name (`nil` = Auto) so the choice survives relaunch; SwiftData migrates the new optional property. Re-extraction is offered for TXT only — EPUB/FB2 declare their own encoding and PDF is already decoded, so the picker is disabled and says so. The placeholder cover is derived from the title at render time, which is why a title change only bumps `updatedAt` and never deletes an embedded `coverPath`. The grid tile also gained a tap-to-open action: T017 exposed opening only through the long-press menu, and this task owns the detail entry point. FlexNative ships no `FLXFormField`, so the sheet uses a labelled row helper composed from tokens around `FLXTextField`/`FLXPicker` rather than forking a component.
