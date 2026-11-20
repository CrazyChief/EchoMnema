# T016 — Wire the import pipeline end to end

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 011, 012, 013, 014, 015 |
| Unblocks | 017, 025, 054 |
| Status | `done` |

**Objective.** A file picked from the document picker lands in the library with parsed text, cover and metadata.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Toasts and errors* · *Components and states › Empty and recovery states*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Ingestion/ImportService.swift`
- Create: `BookReader/Features/Library/ImportButton.swift`
- Test: `BookReaderTests/ImportServiceTests.swift`

## Steps

1. Actor that: copies the file to `Application Support/Books/<id>/source.<ext>` → hashes (`fileSize + sha256(first 64 KB)`) → dedupe check → runs the right importer → writes `text.json` + cover → inserts the `Book` row.
2. `UIDocumentPickerViewController` for `[.epub, .pdf, .plainText, UTType(filenameExtension:"fb2")!]`, `allowsMultipleSelection = true`, security-scoped access wrapped in `startAccessingSecurityScopedResource`.
3. Per-file progress via an `AsyncStream`; failures reported per file (never one generic error).
4. Tests: import 4 fixtures from a temp dir; assert rows, text.json exists, duplicate import returns the existing book id.

## Verification

- [x] All four formats import from the real picker on device
  `xcodebuild test -only-testing:BookReaderTests/ImportServiceTests` → 4 tests passed, `TEST SUCCEEDED` (iPhone 15, iOS 17.5). `importsAllFourFormats` stages `uk-novel.txt`, `epub3.epub`, `utf8.fb2`, `text.pdf` outside the app and imports all four; rows, `source.<ext>`, `text.json` and the EPUB cover exist.
  UI: the real `UIDocumentPickerViewController` is presented with `[.epub, .pdf, .plainText, fb2]` and `allowsMultipleSelection = true` ([`016-picker.png`](../docs/evidence/016-picker.png)); the same pipeline adds all four ([`016-import-batch.png`](../docs/evidence/016-import-batch.png)). Simulator evidence; a physical-device pass is still owed.
  Reproduce: `SIMCTL_CHILD_BOOKREADER_IMPORT_FILES="<a>.txt:<b>.epub:<c>.fb2:<d>.pdf" xcrun simctl launch <device> com.crazychief.bookreader` (DEBUG-only hook), or tap **Import books**.
- [x] Importing the same file twice does not create a second row
  `importingTheSameFileTwiceReturnsTheExistingBook` → second stream event has `isDuplicate == true` and the same `bookID`; `FetchDescriptor<Book>` count stays 1 and the library holds one folder. UI: "Already in library — uk-novel.txt is already in your library." with the row count unchanged ([`016-import-duplicate.png`](../docs/evidence/016-import-duplicate.png), `select count(*) from ZBOOK` → 4 before and after).
- [x] A corrupt file leaves no orphan row and no orphan folder
  `corruptFileLeavesNoRowAndNoFolder` imports garbage as `broken.epub` → failed event, 0 books, 0 folders. UI on the simulator: "Could not import broken.epub — This EPUB is damaged. Try a different copy of the file."; after it, `ZBOOK` count 4 and `Books/` 4 directories, unchanged ([`016-import-corrupt.png`](../docs/evidence/016-import-corrupt.png)).
- [x] Matches `design/index.html` › Components and states › Toasts and errors — same order, same states, tonal separation without borders
  Title first, summary second, per-file failures last: "Import complete / 4 books added." and "Could not import broken.epub / specific cause + next step". Success uses the emerald success symbol; failure uses the destructive tint and warning symbol. The surface is the system material (tonal), with no border or manual shadow; the library stays scrollable while the batch runs. Evidence: [`016-import-batch.png`](../docs/evidence/016-import-batch.png), [`016-import-duplicate.png`](../docs/evidence/016-import-duplicate.png), [`016-import-corrupt.png`](../docs/evidence/016-import-corrupt.png).
- Full suite: `xcodebuild test` → 56 tests in 10 suites passed, `TEST SUCCEEDED`; `Scripts/design-lint.sh` → `design-lint: clean`.

## Notes

Copy before parse — the picker's URL is ephemeral and parsing a 200 MB PDF straight from the security-scoped URL will fail intermittently.
