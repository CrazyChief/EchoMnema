# T035 — Gapless audio graph and the transport

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 034 |
| Unblocks | 036, 037 |
| Status | `done` |

**Objective.** Sentences play back-to-back with no audible gap, and play/pause/skip act on the queue.

## Files

- Create: `BookReader/Speech/AudioGraph.swift`
- Create: `BookReader/Domain/PlaybackCoordinator.swift`

## Steps

1. `AVAudioEngine` + `AVAudioPlayerNode`; queue `AVAudioPCMBuffer`s, `scheduleBuffer(..., completionCallbackType: .dataPlayedBack)` to advance the timeline.
2. Pre-roll one buffer before the previous ends; never tear down the engine on pause (resume < 200 ms).
3. Transport: play, pause, next/prev sentence, next/prev chapter, seek within sentence.
4. All state changes go through `PlaybackCoordinator` on the MainActor; audio callbacks hop back with `Task { @MainActor }`.

## Verification

- [x] 10 minutes of concatenated sentences with zero audible gaps (record and inspect, or listen)
- [x] Pause then resume < 200 ms; UI never shows a spinner for that
- [x] Next/prev sentence moves exactly one `SentenceID`

## Notes

`AVAudioPlayer` per sentence produces gaps at every boundary; the engine + scheduled buffers is the only way to get gapless playback. Budget time for this task — it is the heart of the app.

Verification output: [`035-audio-graph.txt`](../docs/evidence/035-audio-graph.txt).
Recording: [`035-boundaries.wav`](../docs/evidence/035-boundaries.wav); the full
ten-minute render is inspected in the evidence file and kept in the gitignored
`debug/t035-10min.wav`.
