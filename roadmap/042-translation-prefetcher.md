# T042 — Lookahead prefetcher with priorities and cancellation

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 041 |
| Unblocks | 043, 044 |
| Status | `done` |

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

- [x] Simulated 300 ms/sentence engine keeps playback fed after the first 30 s
  `threeHundredMillisecondEngineKeepsPlaybackFed`: a 300 ms fake engine feeds a
  consumer taking one sentence per second for 33 s. `max_wait_after_warmup=0.000s`
  with `engine_calls=45` for 34 consumed sentences.
- [x] Seeking to the end of a chapter never translates the whole chapter
  `seekToChapterEndDoesNotTranslateTheChapter`: 100-sentence chapter, seek to
  sentence 95. The generation bump drops the queue and only `engine_calls=4`
  (`s95...s98`) are made; the test caps the run at 13 calls.
- [x] No duplicate translation of the same sentence while one is in flight
  `noDuplicateTranslationWhileOneIsInFlight` gates the first call, repeats
  `ensureWindow` and `awaitNext`, and the fake engine still sees `s0_calls=1`
  before and after completion.

Output in [`docs/evidence/042-prefetcher.txt`](../docs/evidence/042-prefetcher.txt):
9 tests passed in 34.227 s, full suite 216 tests passed, `design-lint: clean`.

## Notes

Nearest-first ordering matters more than throughput: a FIFO queue that translates 12 sentences in reading order will stall the voice whenever the user seeks, which is when they are least patient.
