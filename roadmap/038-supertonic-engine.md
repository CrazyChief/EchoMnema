# T038 — Implement the Supertonic 3 engine (primary TTS)

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 033, 037 |
| Unblocks | — |
| Status | `done` |

**Objective.** The better-sounding engine, with Ukrainian support and preset voice styles, behind the same protocol.

## Files

- Create: `BookReader/Speech/SupertonicEngine.swift`
- Modify: `BookReader/Resources/models.json`

## Steps

1. Vendor the ONNX Runtime iOS xcframework; port the model-calling code from the upstream `swift/` and `ios/` sample folders (`github.com/Supertone-Inc/supertonic`, archived but public) into `SupertonicEngine`.
2. Inputs: text + voice-style file (`assets/`), language tag optional (the model is language-agnostic but accepts a hint); output 24 kHz mono → `[Float]`.
3. Voices = preset styles (M1, F1 …) plus the expression tags the model supports.
4. Keep the model loaded between sentences; `unload()` on memory warning.
5. Fall back to `PiperEngine` automatically if `load()` throws.

## Verification

- [x] Ukrainian and English sentences both synthesise with Supertonic on device
- [x] First audio after load < 1.5 s for a typical sentence
- [x] Removing the Supertonic model makes the app fall back to Piper with a toast, not a crash

Verified on the physical iPhone 14 and simulator; output, WAVs and screenshot are
in [`docs/evidence/038-supertonic.txt`](../docs/evidence/038-supertonic.txt).

## Notes

The upstream repo was archived 2026-09-09 — no fixes will arrive. Pin the exact model revision in `models.json` and treat the sample code as read-only reference, copied into our own class.
