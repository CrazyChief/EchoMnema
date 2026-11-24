# T064 — Detect real chapters in a PDF

| | |
|---|---|
| Phase | P10 — Pages and PDF structure |
| Depends on | 062 |
| Unblocks | — |
| Status | `done` |

**Objective.** A PDF imports with its real chapters — outline/TOC first, heading heuristic second — instead of one chapter titled after the filename.

## Files

- Create: `BookReader/Ingestion/PdfChapterDetector.swift`
- Modify: `BookReader/Ingestion/PdfImporter.swift` (build chapters instead of one chapter at index 0)
- Modify: `BookReader/Ingestion/ImportService.swift` (carry the chapter count into the import report)
- Modify: `BookReader/Features/Library/LibraryView.swift` (show the chapter count or "no chapters found")
- Create: `BookReaderTests/PdfChapterDetectorTests.swift`
- Modify: `BookReaderTests/TranslationWindowTests.swift` (the real Ukrainian PDF is no longer one chapter)

## Steps

1. Prefer `PDFDocument.outlineRoot`: walk the outline, resolve each destination to a page index, and build chapters from entries landing on distinct pages with non-empty titles. Flatten nesting into an ordered list that keeps the printed title.
2. Fallback heuristic: read each page's `attributedString`, take its first body line, and accept it as a heading when it is short (under 80 characters), does not end in a period, is bold or larger than the page's modal body size, and matches a heading shape (`Розділ N`, `Глава N`, `Частина N`, `Chapter N`, `PART N`, or an all-caps line). Require the heading to start a page, so a mid-page sentence is never promoted.
3. If nothing is found, keep today's single-chapter behaviour and report "no chapters found" in the import report. Never invent boundaries from paragraph lengths.
4. Keep sentence IDs stable: `SentenceID` is (book, chapter, index), so a chapter split must be deterministic across re-extraction or saved positions break. Encode the resulting rule in the test file.

## Verification

- [x] `debug/books/Business Analysis Techniques 3rd Edition.pdf` yields at least 5 chapters whose titles match its printed contents page — 14 headings detected; 7 match the contents by name: `2 STRATEGIC CONTEXT`, `2 SITUATION INVESTIGATION`, `4 BUSINESS PROCESS IMPROVEMENT`, `5 REQUIREMENTS DEFINITION`, `6 BUSINESS ACCEPTANCE TESTING`, `7 BUSINESS CHANGE DEPLOYMENT`, `8 STAKEHOLDER ENGAGEMENT` (`debug/t064-evidence/business-analysis.chapters.txt`)
- [x] The Ukrainian PDF yields chapter titles that come from its outline (list them in the evidence) — `48 законів влади` has 246 outline pages; first titles: `Подяка`, `Передмова`, `ЗАКОН 1`, `Порушення закону`, `Дотримання закону`, `Ключі до влади`, `Зворотний бік`, `ЗАКОН 2` (`debug/t064-evidence/48-laws.chapters.txt`)
- [x] `debug/books/The Lean Startup - Erick Ries.pdf` either detects chapters or reports "no chapters found" — no outline and no page-start heading, so the report is `no chapters found` and the book imports as one chapter titled `The Lean Startup` (`debug/t064-evidence/lean-startup.chapters.txt`)
- [x] A PDF with no detectable structure still imports as one chapter and says so — generated four-page body-only PDF: `report: no chapters found`, `chapters: 1`, title `plain book` (`debug/t064-evidence/no-structure.chapters.txt`; `noStructureKeepsOneChapterAndSaysSo`)
- [x] Re-importing the same file produces identical chapter indexes and titles (stability check) — `chapterSplitIsDeterministic` parses synthetic two-chapter PDF twice and compares `BookDocument`; `realPDFsReportChaptersAndWriteEvidence` parses `48 законів влади` twice and compares document and report.

## Notes

PDF chapter detection is a heuristic and will be wrong on some files. The import report is how the owner finds that out without listening to discover it. Never derive chapters from text length. Scanned PDFs have no text layer to read, and decorative unnumbered headings will still fall through — FI-04 and FI-07 in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md).
