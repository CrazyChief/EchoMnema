# T024 — Empty, loading, error and toast states

| | |
|---|---|
| Phase | P2 — Library UI |
| Depends on | 017 |
| Unblocks | — |
| Status | `done` |

**Objective.** Every library surface has a designed state instead of a blank screen.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Empty and recovery states* · *Components and states › Toasts and errors* · *Components and states › Progress and loading*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Library/LibraryEmptyViews.swift`
- Modify: `BookReader/Features/Library/LibraryView.swift`

## Steps

1. Empty library: `FLXEmpty` (icon `books.vertical`, title "No books yet", description, primary "Import books").
2. Filtered-empty: `FLXEmpty` with "Nothing matches these filters" + secondary "Clear filters".
3. Importing: skeleton tiles (`FLXSkeleton`) under the grid + per-file `FLXToast` on completion.
4. Import failure: `FLXToast` with the file name and the specific reason (DRM, needsOCR, corrupt).

## Verification

- [x] All four states reachable and visually correct on device
  Visual run on iPhone 15 (iOS 17.5): empty library shows `FLXEmpty` with `books.vertical`, **No books yet**, the import description and one emerald **Import books** primary ([`024-empty.png`](../docs/evidence/024-empty.png)); query `zzzz` shows **Nothing matches these filters** with one secondary **Clear filters**, which restores the grid when tapped ([`024-filtered-empty.png`](../docs/evidence/024-filtered-empty.png), [`024-clear-filters.png`](../docs/evidence/024-clear-filters.png)); a 2.9 MB TXT import shows a pulsing `FLXSkeleton` cover tile under the real grid ([`024-skeleton-under-grid.png`](../docs/evidence/024-skeleton-under-grid.png)); single-file failures name the file and the cause for DRM, scanned/needsOCR and corrupt EPUB ([`024-drm-failure.png`](../docs/evidence/024-drm-failure.png), [`024-ocr-failure.png`](../docs/evidence/024-ocr-failure.png), [`024-corrupt-failure.png`](../docs/evidence/024-corrupt-failure.png)). The same signed build installs and launches on the connected iPhone 14 (`devicectl device install` / `process launch` → "Launched application with com.crazychief.bookreader bundle identifier").
- [x] No state shows a bordered container or a default grey placeholder
  None of the four surfaces draws a stroke or shadow: `FLXEmptyMedia` uses `theme.colors.muted` with `theme.colors.foreground`, the empty action is the shared `FLXButton`, and `FLXSkeleton` fills with `theme.colors.accent`; the skeleton card repeats `theme.colors.card` and `theme.radius.lg` from `BookTile`. `Scripts/design-lint.sh` → `design-lint: clean`.
- [x] Matches `design/index.html` › Components and states › Empty and recovery states — same order, same states, tonal separation without borders
  Copy and order follow the reference: **No books yet** → **Import books**; **Nothing matches these filters** → **Clear filters**; failure toasts carry a symbol, the file name and a specific next step. A five-file batch produces one toast, not five: 4 added + 1 corrupt collapses to **Imported 4 of 5 · One file needs attention.** with a **Details** action that opens the per-file list ([`024-import-report.png`](../docs/evidence/024-import-report.png), [`024-import-details.png`](../docs/evidence/024-import-details.png)). The DRM check is covered by `EpubImporterTests.rejectsDrmProtectedArchiveBeforeParsing()`; full suite `xcodebuild test` → **108 tests in 17 suites passed**, `TEST SUCCEEDED`.

## Notes

Toasts stack: importing 5 files must not queue 5 identical toasts — collapse to "Imported 4 of 5" with a detail on tap.
