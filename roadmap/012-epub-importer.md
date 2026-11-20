# T012 — Implement the EPUB importer (EPUB 2 + 3)

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009, 010 |
| Unblocks | 016 |
| Status | `todo` |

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

- [ ] Both fixtures import with correct chapter counts and titles
- [ ] `grep '<' text.json` finds no markup
- [ ] OPF spine order is respected even when filenames sort differently

## Notes

Spine order ≠ file-name order. Sorting by filename is the classic EPUB bug that silently scrambles the book. Also skip non-linear spine items (`linear="no"`).
