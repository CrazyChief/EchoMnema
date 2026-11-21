# T034 — Sentence queue: chunking, prefetch, cancellation, cache

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 033 |
| Unblocks | 035, 045 |
| Status | `done` |

**Objective.** Audio for the next sentences is already synthesised before the voice needs it, and any seek discards work in flight.

## Files

- Create: `BookReader/Speech/SynthesisQueue.swift`
- Create: `BookReader/Speech/AudioCache.swift`
- Test: `BookReaderTests/SynthesisQueueTests.swift`

## Steps

1. Actor with up to 3 in-flight synthesis tasks, results delivered in cursor order regardless of completion order.
2. Sentences over 400 characters split at clause boundaries (`,`, `;`, `:` near the midpoint) into TTS-safe sub-chunks, synthesised separately and concatenated into one audio buffer — the cursor still advances once per sentence.
3. Cache lookup first: `sha256(text + voiceID + engineID + rate)` → WAV at `Application Support/Audio/<bookID>/<hash>.wav`; LRU capped at 500 MB.
4. Cancellation is a **generation counter**, not only `Task.cancel()`: a seek/voice change bumps the generation and any result from an older generation is dropped.
5. On synthesis failure: one retry, then report to the coordinator (stop + toast by default, configurable to skip).

## Verification

- [x] 60 sentences synthesised with the fake engine: playback never starves
- [x] Seek to sentence 40 mid-synthesis → no audio from sentences 2–5 plays afterwards
- [x] A 600-character sentence produces a single cursor step and continuous audio
- [x] Second play of the same sentence performs no engine call (assert via fake engine counter)
- [x] Cache stays under the cap (LRU evicts oldest)

## Notes

ONNX inference is not interruptible mid-call — the generation counter is what actually saves you, because `Task.cancel()` only stops work between steps.

Verification output: [`034-synthesis.txt`](../docs/evidence/034-synthesis.txt).
