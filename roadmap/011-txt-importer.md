# T011 — Implement the TXT importer

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009, 010 |
| Unblocks | 016 |
| Status | `done` |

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

- [x] Fixture (CP1251, `uk-novel.txt`) imports as 3 chapters / 5 paragraphs / 10 sentences, first `Місто прокидалося поволі.`, last `Дош ущух.` — `xcodebuild test -only-testing:BookReaderTests/TxtImporterTests` → 7 tests passed, `TEST SUCCEEDED` (iPhone 15, iOS 17.5)
- [x] 5 MB TXT imports in 0.810 s in a release build (`-configuration Release ENABLE_TESTABILITY=YES`, `importsFiveMegabytesInUnderTwoSeconds`, 30 000+ sentences); 0.864 s in debug

## Notes

Never `String(contentsOf:)` on a 100 MB file in one shot without an autoreleasepool; the importer is chunked per double-newline block.
