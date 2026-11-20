# T030 — Pair audio position with the sentence model

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 027 |
| Unblocks | 031 |
| Status | `todo` |

**Objective.** One source of truth maps audio time to a `SentenceID` so the reader, player and progress agree.

## Files

- Create: `BookReader/Domain/PlaybackTimeline.swift`
- Test: `BookReaderTests/PlaybackTimelineTests.swift`

## Steps

1. The timeline holds `[(SentenceID, durationSeconds)]` for the queued window; current time → binary search → `SentenceID` + offset within the sentence.
2. Emits `.sentenceChanged(SentenceID)` exactly once per boundary (no duplicates, no drops) — test with a synthetic timeline and a fake clock.
3. Handles the gapless case: boundaries derive from buffer durations, not from the audio hardware clock alone.

## Verification

- [ ] Synthetic 100-sentence timeline: advancing the clock produces exactly 100 change events in order
- [ ] Seeking backwards to sentence 40 emits one event for 40 and none for 41…99

## Notes

This is the piece that makes R13 ("the cursor moves") deterministic. Keep it pure and unit-tested — it must not touch AVAudioEngine directly.
