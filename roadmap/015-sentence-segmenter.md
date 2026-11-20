# T015 — Implement the en/uk sentence segmenter

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009 |
| Unblocks | 016 |
| Status | `done` |

**Objective.** Text splits into sentences that end on real boundaries in English and Ukrainian.

## Files

- Create: `BookReader/Ingestion/SentenceSegmenter.swift`
- Test: `BookReaderTests/SentenceSegmenterTests.swift`

## Steps

1. Implement a rule-based segmenter over character scanning (not regex-only) with a protection list: initials (`J. R. R.`), titles (`Mr.`, `Dr.`, `проф.`, `пан`), abbreviations (`e.g.`, `i.e.`, `т.д.`, `т.п.`), decimals (`3.14`), ordinals (`1890-ті`, `2-й`), ellipses (`…`, `...`), and closing quotes/brackets after the terminator.
2. Treat `？！` and `?!` as terminators; keep the terminator with its sentence.
3. Dialogue with dashes (`— Привіт.`) starts a new sentence at the dash.
4. Write a 20-case table-driven test (10 EN, 10 UK) with the expected sentence arrays.
5. Never emit empty or whitespace-only sentences.

## Verification

- [x] All 20 cases pass
  `xcodebuild test -only-testing:BookReaderTests/SentenceSegmenterTests` → `segments(_:) with 20 test cases passed`, 5 tests in 1 suite, `TEST SUCCEEDED` (iPhone 15 simulator).
- [x] A 10 000-sentence chapter segments in < 300 ms
  `tenThousandSentencesSegmentUnder300Milliseconds` → `10 000 sentences segmented in 0.112562 seconds`, suite passed in 0.144 s.
- [x] `«…»` and `“…”` never split a sentence
  `quotesNeverSplitASentence` asserts both quoted forms stay a single sentence; passed.
- Full suite: `xcodebuild test` → 52 tests in 9 suites passed, `TEST SUCCEEDED`.

## Notes

This is the single most reused function in the app: cursor movement, TTS chunking, translation unit and cache keys all ride on it. Get the table green before any importer depends on it.
