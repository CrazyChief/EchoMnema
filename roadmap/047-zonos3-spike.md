# T047 — SPIKE (gate): ZONOS3-Mini voice cloning on iOS

| | |
|---|---|
| Phase | P6 — Voice cloning |
| Depends on | 033 |
| Unblocks | 048 |
| Status | `todo` |

**Objective.** A hard go/no-go: can ZONOS3-Mini produce intelligible Ukrainian narration from a 15 s reference clip on device?

## Files

- Create: `BookReader/Speech/ZonosCloneEngine.swift` (spike branch)
- Create: `docs/06-cloning-spike.md`

## Steps

1. Timebox: 3 working days. Do not let this block P0–P5.
2. Fetch the Apache-2.0 weights (`Zyphra/ZONOS3-Mini`) and the native C++/GGML runtime from `github.com/Zyphra/ZONOS3-Mini`.
3. Cross-compile the runtime for arm64 + arm64-simulator; wrap the generate call in a minimal C API and bridge it into Swift.
4. Feed a 15 s Ukrainian reference clip + a Ukrainian test sentence.
5. Record in the doc: build effort, model size, load time, RTF (real-time factor), memory, and a subjective quality note.

## Verification

- [ ] **Gate met:** one intelligible Ukrainian sentence, generated on device, from a 15 s reference, at RTF < 1.0
- [ ] **Gate missed:** the doc states exactly which step failed (build, memory, quality, latency) and the feature falls back to preset voices

## Notes

Do not spend more than the timebox chasing the build. A missed gate is a valid, documented outcome — the `TTSEngine` protocol means the app ships fine without it, which is precisely why this is a separate phase.
