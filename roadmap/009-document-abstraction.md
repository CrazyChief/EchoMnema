# T009 — Define BookDocument, SentenceID and the canonical text format

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 007 |
| Unblocks | 010, 011, 012, 013, 014, 015 |
| Status | `done` |

**Objective.** Importers have one target type: ordered chapters of paragraphs of sentences, each sentence addressable by a stable ID.

## Files

- Create: `BookReader/Ingestion/BookDocument.swift`
- Create: `BookReader/Domain/Cursor.swift`
- Test: `BookReaderTests/BookDocumentTests.swift`

## Steps

1. Define `struct Sentence { let id: SentenceID; let text: String }`, `struct Paragraph { let sentences: [Sentence] }`, `struct Chapter { let index: Int; let title: String?; let paragraphs: [Paragraph] }`, `struct BookDocument { let chapters: [Chapter] }`.
2. Implement `SentenceID` exactly as in architecture §4 and make `BookDocument` `Codable` (this is `text.json`).
3. Add `func sentence(at: SentenceID) -> Sentence?`, `var totalSentences: Int`, `func chapterIndex(for: SentenceID) -> Int`.
4. Tests: encode → decode round-trip; lookup by ID returns the same text; a missing ID returns nil.

## Verification

- [x] `xcodebuild test -only-testing:BookReaderTests/BookDocumentTests` → passes: 4 tests, `TEST SUCCEEDED` (iPhone 15, iOS 17.5)
- [x] Encoded JSON for a 2-chapter fixture contains chapter/sentence indices, not nested Swift types: `{"chapters":[{"index":0,"paragraphs":[{"sentences":[{"id":{"bookID":"…","chapter":0,"index":0},"text":"Alpha."}]}],"title":"One"},{"index":1,…}]}` — asserted structurally in `encodedJSONIsPlainIndices`

## Notes

`SentenceID` is the cache key for TTS, translation and progress. Changing its shape later invalidates every cache — get it right here.

`Chapter` is nested as `BookDocument.Chapter` because T007 already owns the top-level SwiftData `Chapter` name. `SentenceID` lives in `Domain/Cursor.swift` per the §2 layout. `chapterIndex(for:)` returns `-1` for an ID absent from the document.
