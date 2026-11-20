# T050 — End-to-end custom narration and graceful fallback

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 049 |
| Unblocks | 053 |
| Status | `todo` |

**Objective.** A custom voice narrates a whole passage, and every failure path degrades to a preset voice without losing the cursor.

## Files

- Create: `BookReader/Speech/CustomVoiceEngine.swift`
- Modify: `BookReader/Domain/PlaybackCoordinator.swift`

## Steps

1. `CustomVoiceEngine` reuses the sherpa-onnx VITS implementation from task 033 with the imported model path — no second runtime.
2. Cache key includes the custom voice ID; chunk long sentences exactly as task 034 so latency stays bounded.
3. Every failure path (model file missing, load error, OOM, timeout) falls back to the preset voice with a single toast per session, not per sentence, and continues from the same `SentenceID`.
4. Measure: RTF custom vs preset, memory delta, and whether playback stays gapless across a voice switch.

## Verification

- [ ] 5 minutes of custom-voice narration plays without gaps
- [ ] Deleting the model file mid-playback falls back audibly and continues from the same sentence
- [ ] Cache hits mean re-listening costs no inference
- [ ] Switching voice mid-book re-synthesises from the cursor, not from the chapter start

## Notes

If task 047's gate failed, implement only the fallback path and mark the custom-voice half deferred. The acceptance then reads: the app never breaks because a voice is missing.
