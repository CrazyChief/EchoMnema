# T050 — End-to-end cloned narration and graceful fallback

| | |
|---|---|
| Phase | P6 — Voice cloning |
| Depends on | 049 |
| Unblocks | 053 |
| Status | `todo` |

**Objective.** A cloned voice narrates a whole passage, and everything works when it cannot.

## Files

- Modify: `BookReader/Speech/ZonosCloneEngine.swift`
- Modify: `BookReader/Domain/PlaybackCoordinator.swift`

## Steps

1. Synthesise per sentence with the reference clip; cache key includes `voiceProfileID`.
2. Chunk long sentences the same way as task 034 so cloning latency stays bounded.
3. Every failure path (engine missing, OOM, timeout) falls back to the preset voice with a single toast per session, not per sentence.
4. Measure: RTF for cloning vs preset, memory delta, and whether playback stays gapless.

## Verification

- [ ] 5 minutes of cloned narration plays without gaps (if the gate passed)
- [ ] Killing the engine mid-playback falls back audibly and continues from the same sentence
- [ ] Cache hit rate means re-listening costs no clone inference

## Notes

If the gate in task 047 failed, implement this task's fallback-only path and mark the cloning half as deferred — the acceptance is then "the app never breaks because a voice is missing".
