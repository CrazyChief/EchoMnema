# T042 — Lookahead prefetcher with priorities and cancellation

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 041 |
| Unblocks | 043, 044 |
| Status | `todo` |

**Objective.** Translated sentences stay ≥12 ahead of the cursor, and seeking restarts the window instantly.

## Files

- Create: `BookReader/Domain/TranslationPrefetcher.swift`
- Test: `BookReaderTests/TranslationPrefetcherTests.swift`

## Steps

1. Actor maintaining a window `[cursor, cursor+12]`; a single worker drains nearest-first so a stall delays the closest sentence least.
2. Low-water mark of 2: `awaitNext(cursor)` suspends the caller rather than returning an untranslated sentence.
3. Seek/chapter change → bump generation, clear the in-flight queue, restart from the new cursor.
4. Batch where the engine allows it (Apple translates arrays; Qwen3 does one call per sentence with shared context).
5. Tests with a fake engine that has artificial latency: assert ordering, starvation behaviour and post-seek behaviour.

## Verification

- [ ] Simulated 300 ms/sentence engine keeps playback fed after the first 30 s
- [ ] Seeking to the end of a chapter never translates the whole chapter
- [ ] No duplicate translation of the same sentence while one is in flight

## Notes

Nearest-first ordering matters more than throughput: a FIFO queue that translates 12 sentences in reading order will stall the voice whenever the user seeks, which is when they are least patient.
