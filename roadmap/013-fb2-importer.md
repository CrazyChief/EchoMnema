# T013 — Implement the FB2 importer

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009, 010 |
| Unblocks | 016 |
| Status | `todo` |

**Objective.** FB2 books import, including windows-1251 files and the embedded cover.

## Files

- Create: `BookReader/Ingestion/Fb2Importer.swift`
- Test: `BookReaderTests/Fb2ImporterTests.swift`
- Create fixtures: `BookReaderTests/Fixtures/fb2/{utf8.fb2,cp1251.fb2}`

## Steps

1. Stream-parse XML with `XMLParser` (`<body>`, `<section>`, `<title>`, `<p>`, `<epigraph>`, `<poem>`, `<cite>`, `<binary>`).
2. Each `<section>` with a `<title>` becomes a chapter; nested sections flatten with `Parent > Child` titles.
3. Decode only the cover `<binary>` (first `id` referenced by `<coverpage>`) to a JPEG/PNG file; ignore other binaries entirely.
4. Handle the cp1251 fixture via the encoding detector.
5. Tests: chapter counts, Cyrillic text intact in both fixtures, cover written to disk.

## Verification

- [ ] Both fixtures import; cp1251 text is not mojibake
- [ ] Memory peak stays < 60 MB for a book with 20 MB of inline images

## Notes

FB2 files can inline megabytes of base64 images. If you decode all `<binary>` elements you will blow the memory budget for no benefit — only the cover is needed.
