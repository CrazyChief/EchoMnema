# T012 — Implement the EPUB importer (EPUB 2 + 3)

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009, 010 |
| Unblocks | 016 |
| Status | `done` |

**Objective.** EPUB books import with spine order, chapter titles from the nav document, and a cover.

## Files

- Create: `BookReader/Ingestion/EpubImporter.swift`
- Create: `BookReader/Ingestion/HTMLTextExtractor.swift`
- Test: `BookReaderTests/EpubImporterTests.swift`
- Create fixtures: `BookReaderTests/Fixtures/epub/{epub2.epub,epub3.epub}`
- Modify: `BookReader.xcodeproj` (add the ZIPFoundation package)

## Steps

1. Add the SPM dependency `ZIPFoundation`.
2. Read `META-INF/container.xml` → rootfile path; parse the OPF for `manifest`, `spine`, `metadata` (title, creator, language) and the cover item (`properties="cover-image"`, or `<meta name="cover">` for EPUB 2).
3. Walk `spine` in order; for each `itemref` read the XHTML resource and extract text with `HTMLTextExtractor` (block tags → paragraph breaks, strip tags/entities/scripts/styles).
4. Chapter titles: EPUB 3 `nav` doc or EPUB 2 `toc.ncx` `navPoint`s, matched by href (ignore the fragment); fall back to the first `<h1>`/`<h2>` of the document.
5. Tests: chapter count matches spine, titles are non-nil, cover bytes are a valid image, no HTML tags survive in sentence text.

## Verification

- [x] Both fixtures import with correct chapter counts and titles
  `epub2`: `chapters=3 titles=["Розділ дев'ятий", "Розділ перший", "Розділ другий"]`
  `epub3`: `chapters=3 titles=["Chapter Two", "Chapter One", "Heading Three"]`
  `Test run with 35 tests in 6 suites passed` (`TEST SUCCEEDED`)
- [x] `grep '<' text.json` finds no markup
  `grep '<' /tmp/epub2-text.json /tmp/epub3-text.json` → no output, exit 1
- [x] OPF spine order is respected even when filenames sort differently
  `epub2` spine `ch09, ch01, ch02` (file-name order would be `ch01, ch02, ch09`), `epub3` spine `p2, p1, notes(linear="no"), p3` → 3 chapters in `p2, p1, p3` order, `notes` absent

## Notes

Spine order ≠ file-name order. Sorting by filename is the classic EPUB bug that silently scrambles the book. Also skip non-linear spine items (`linear="no"`).
