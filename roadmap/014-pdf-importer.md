# T014 — Implement the PDF importer with scanned-PDF detection

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009 |
| Unblocks | 016 |
| Status | `todo` |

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

- [ ] Text fixture imports; scanned fixture surfaces the `needsOCR` message in the UI
- [ ] Importing a 200-page PDF does not block the main thread (assert by importing on a background actor)

## Notes

Two-column PDFs will interleave lines. That is accepted degradation, documented in F2 — do not build a layout analyser for it.
