# T011 — Implement the TXT importer

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009, 010 |
| Unblocks | 016 |
| Status | `todo` |

**Objective.** A plain-text book becomes a BookDocument with paragraphs and, where the file allows, chapters.

## Files

- Create: `BookReader/Ingestion/TxtImporter.swift`
- Test: `BookReaderTests/TxtImporterTests.swift`
- Create fixture: `BookReaderTests/Fixtures/txt/uk-novel.txt`

## Steps

1. Detect encoding (task 010), normalise CRLF/CR → LF.
2. Split paragraphs on one-or-more blank lines; trim each.
3. Chapter heuristic: a paragraph is a chapter heading if it is < 80 chars, contains no terminal punctuation, and either matches `(?i)^(chapter|розділ|part|глава)\b` or is surrounded by blank lines and preceded by a number — otherwise the book is one chapter titled from the filename (documented behaviour, not a bug).
4. Tests: paragraph count, chapter count, first/last sentence text, no empty sentences.

## Verification

- [ ] Fixture imports with the expected chapter/paragraph counts
- [ ] A 5 MB TXT imports in < 2 s in a release build

## Notes

Never `String(contentsOf:)` on a 100 MB file in one shot without an autoreleasepool; the importer is chunked per double-newline block.
