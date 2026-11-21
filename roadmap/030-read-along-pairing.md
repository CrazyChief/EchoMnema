# T030 — Pair audio position with the sentence model

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 027 |
| Unblocks | 031 |
| Status | `done` |

**Objective.** One source of truth maps audio time to a `SentenceID` so the reader, player and progress agree.

## Files

- Create: `BookReader/Domain/PlaybackTimeline.swift`
- Test: `BookReaderTests/PlaybackTimelineTests.swift`

## Steps

1. The timeline holds `[(SentenceID, durationSeconds)]` for the queued window; current time → binary search → `SentenceID` + offset within the sentence.
2. Emits `.sentenceChanged(SentenceID)` exactly once per boundary (no duplicates, no drops) — test with a synthetic timeline and a fake clock.
3. Handles the gapless case: boundaries derive from buffer durations, not from the audio hardware clock alone.

## Verification

- [x] Synthetic 100-sentence timeline: advancing the clock produces exactly 100 change events in order
  `advancingAClockEmitsEveryBoundaryOnceInOrder` advances in 0.05 s ticks over 100 one-second sentences → exactly 100 unique events, indices 0…99 in order. `xcodebuild test -only-testing:BookReaderTests/PlaybackTimelineTests` → **4 tests in 1 suite passed**, `TEST SUCCEEDED`.
- [x] Seeking backwards to sentence 40 emits one event for 40 and none for 41…99
  `seekingBackwardsDoesNotReplayForwardBoundaries` seeks from 90.5 s to 40.5 s: one event for sentence 40, advancing to the same time emits nothing, and only the next tick emits 41.

## Notes

This is the piece that makes R13 ("the cursor moves") deterministic. Keep it pure and unit-tested — it must not touch AVAudioEngine directly.

Landed with T028 because T028's ±0.5 s resume needed the cursor; `ReaderView`'s debug timeline driver consumes it until T031/T036 supply real playback.
