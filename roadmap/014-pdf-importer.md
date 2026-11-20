# T014 — Implement the PDF importer with scanned-PDF detection

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009 |
| Unblocks | 016 |
| Status | `done` |

**Objective.** Text PDFs import; scanned PDFs are refused with a clear message instead of producing an empty book.

## Files

- Create: `BookReader/Ingestion/PdfImporter.swift`
- Test: `BookReaderTests/PdfImporterTests.swift`
- Create fixtures: `BookReaderTests/Fixtures/pdf/{text.pdf,scanned.pdf}`

## Steps

1. For each `PDFPage`, read `page.string`; join pages with a paragraph break; skip empty pages.
2. Scanned detection: if > 80 % of pages yield < 20 non-whitespace characters, throw `ImportError.needsOCR`.
3. Strip running headers/footers heuristically: a line repeating on > 60 % of pages is dropped.
4. Tests: text PDF yields > 100 sentences; scanned fixture throws `needsOCR`; header repetition is removed.

## Verification

- [x] Text fixture imports; scanned fixture surfaces the `needsOCR` message
  `xcodebuild test -only-testing:BookReaderTests/PdfImporterTests` → 6 tests passed, `TEST SUCCEEDED` (iPhone 15, iOS 17.5)
  `text.pdf`: 1 chapter, 6 page-paragraphs, 144 sentences, header stripped. `scanned.pdf`: throws `ImportError.needsOCR`, whose `errorDescription` is `"This PDF looks scanned. Importing it needs OCR, which is not available yet."` (asserted by `needsOCRMessageIsReaderFacing`).
  The toast that renders this string belongs to T016 (`ImportButton.swift`); no import surface exists before it, so the message is verified at the error boundary here.
- [x] Importing a 200-page PDF does not block the main thread (assert by importing on a background actor)
  `importsTwoHundredPagesOffTheMainThread` → 200 page-paragraphs, 600 sentences, `Thread.isMainThread == false` inside the importing actor; passed in 0.325 s.
- Full suite: `xcodebuild test` → 47 tests in 8 suites passed, `TEST SUCCEEDED`

## Notes

Two-column PDFs will interleave lines. That is accepted degradation, documented in F2 — do not build a layout analyser for it.
