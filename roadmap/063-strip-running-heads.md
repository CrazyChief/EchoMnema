# T063 — Remove running heads, footers and page numbers by page zone

| | |
|---|---|
| Phase | P10 — Pages and PDF structure |
| Depends on | 062 |
| Unblocks | — |
| Status | `done` |

**Objective.** No running header, footer or bare page number reaches the reader text — and therefore none is narrated — including heads that change per chapter and numbers that are unique per page.

## Files

- Modify: `BookReader/Ingestion/PdfImporter.swift` (`repeatedLines` → zone-based removal)
- Create: `BookReaderTests/RunningHeadTests.swift`

## Steps

1. Root cause: `repeatedLines` drops a line only when it appears on more than 60 % of the document's pages. Alternating running heads ("Розділ 3" / "Частина II") and page numbers — unique on every page — never reach that threshold, so they are imported as body text and spoken.
2. Replace it with zone rules. Consider only the top and bottom band of each page (a line-index band, refined by `PDFPage` text bounds when available): drop a band line when it is (a) digits only, digits with roman numerals, or matches `Стор. 12` / `- 12 -` / `12 | Розділ`, (b) present in the same band on at least 3 pages, or (c) equal to that page's own number. Never drop a line from the middle band.
3. Strip a band line that duplicates the chapter title, and keep the ≥3-page guard so a one- or two-page document never loses body text.
4. Log the removal into the import report — count plus three examples — so a wrong rule is visible in one import instead of after an hour of listening.

## Verification

- [x] For `debug/books/48 законів влади.pdf` and the technical-analysis PDF, no paragraph in the resulting `text.json` consists only of a page number (grep count 0)
- [x] Three pages across a chapter break narrate with no header or footer spoken (name the page numbers in the evidence)
- [x] A 2-page PDF keeps all of its text
- [x] A short repeated body line that is not in the top or bottom band survives
- [x] The import report lists what was removed and it is plausible on inspection

## Notes

Page numbers are the hard case: unique per page, so any repetition-based rule misses them forever. The zone plus shape rules are what catch them — which is why this depends on the page model.
