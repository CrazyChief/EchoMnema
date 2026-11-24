# T062 — Make pages first-class: persist them and surface them

| | |
|---|---|
| Phase | P10 — Pages and PDF structure |
| Depends on | 014, 016 |
| Unblocks | 063, 064, 065 |
| Status | `done` |

**Objective.** A PDF's pages survive extraction, are persisted, and appear as "Page 42 of 380" in the reader, the player and the detail screen; a book without pages shows nothing rather than a zero.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Reader* · *Product screen blueprints › Now Playing* · *Product screen blueprints › Book detail*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Ingestion/BookDocument.swift` (`Paragraph` gains `page: Int?`, plus page lookups)
- Modify: `BookReader/Ingestion/PdfImporter.swift` (carry the page index)
- Modify: `BookReader/Ingestion/TxtImporter.swift` (pages stay `nil`)
- Modify: `BookReader/Ingestion/ImportService.swift` (decode compatibility, re-extraction)
- Modify: `BookReader/Features/Reader/ReaderView.swift` (page in the header)
- Modify: `BookReader/Features/Player/NowPlayingSheet.swift` (page in the transport)
- Create: `BookReaderTests/PageModelTests.swift`

## Steps

1. `Paragraph` gains `let page: Int?`; `BookDocument` gains `pageCount` and `page(for: SentenceID)`, both computed from the chapters. Decoding must default to `nil` so the `text.json` files already in the library stay readable — opening an old book must not require a re-import.
2. `PdfImporter` already iterates `0..<pdf.pageCount`; carry that index into every `Paragraph` it creates (1-based for display only, 0-based in storage — pick one and say which in the type's doc comment).
3. Reader header: when the current sentence has a page, show "Page N of M" / "Стор. N з M" beside the chapter label; when it does not, show the chapter label alone. Never render "Page 0 of 0".
4. Now Playing repeats that label in its chapter line; `BookDetailView` shows the page count where it already shows chapters and words.
5. Progress identity stays sentence-based (`ReadingPosition`, `ProgressStore`): a page is a display projection, never a second cursor.
6. Re-extraction — already supported — is the only way an existing import gains pages; write the resulting page count into the import report.

## Verification

- [x] `PageModelTests` opens `debug/books/48 законів влади.pdf` and asserts `document.pageCount == pdf.pageCount` against PDFKit in the test, with no hard-coded number
- [x] A `text.json` written before this task still opens and reads, with no page label shown
- [x] Reader shows "Стор. N з M" for the Ukrainian PDF and "Page N of M" for an English one (device screenshots)
- [x] Now Playing shows the same number as the reader at the same sentence
- [x] A `.txt` book shows no page label anywhere

## Notes

Adding a field to `Paragraph` changes the persisted schema. Old files must decode and new files must not break the reader if the field is absent — test both directions, not just the happy path. Pagination (T065) consumes this model, and the continuous reader stays the default until it lands; a printed page is never presented as if it were a screen page (FI-03 in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md)).
