# T050 — End-to-end custom narration and graceful fallback

| | |
|---|---|
| Phase | P6 — Custom voice |
| Depends on | 049 |
| Unblocks | 053 |
| Status | `blocked` |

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

## Deferral (2026-11-23)

**Deferred with T049.** There is no custom voice to narrate, so the
custom-narration half is out of scope. The failure/fallback path is still worth
having for any future voice, but it is not a release requirement now; fold it
into T053/T055 only if a voice ships. `T053` no longer depends on this task.

## Notes

If task 047's gate failed, implement only the fallback path and mark the custom-voice half deferred. The acceptance then reads: the app never breaks because a voice is missing.

## Decisions (2026-11-23)

- T047 missed on quality, so the **fallback half ships now**: missing, corrupt,
  OOM or timed-out voice falls back to the preset with one toast per session and
  continues from the same `SentenceID`.
- Full custom narration is **Experimental, default off**, until the macOS
  trainer clears the quality gate (target ≥9/10; T047 reference is 7/10).
- Keep the same sherpa-onnx VITS path and sentence chunking; no second runtime.
- Larger models are out of scope for this task; they use paired streaming
  (`docs/07-feature-request.md` FR-06).
- Measure RTF/memory with the 77 MB T047 voice: reference 0.059 RTF,
  158.7 MB loaded on iPhone 14.
