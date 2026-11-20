# T015 — Implement the en/uk sentence segmenter

| | |
|---|---|
| Phase | P1 — Ingestion |
| Depends on | 009 |
| Unblocks | 016 |
| Status | `todo` |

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

- [ ] All 20 cases pass
- [ ] A 10 000-sentence chapter segments in < 300 ms
- [ ] `«…»` and `“…”` never split a sentence

## Notes

This is the single most reused function in the app: cursor movement, TTS chunking, translation unit and cache keys all ride on it. Get the table green before any importer depends on it.
