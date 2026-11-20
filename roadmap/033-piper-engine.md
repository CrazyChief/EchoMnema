# T033 — Implement the Piper/sherpa-onnx TTS engine (uk + en)

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 032 |
| Unblocks | 034, 038, 047 |
| Status | `todo` |

**Objective.** Ukrainian and English narration works on device with a 77 MB model — the guaranteed-working baseline.

## Files

- Create: `BookReader/Speech/PiperEngine.swift`
- Modify: `BookReader.xcodeproj` (add sherpa-onnx XCFramework)
- Test: `BookReaderTests/PiperEngineTests.swift`

## Steps

1. Add the sherpa-onnx XCFramework (its Swift API wraps VITS/Piper TTS). Do not expect SPM to resolve it — the repo has no root `Package.swift`; add the built XCFramework to the target directly.
2. Map `sherpaOnnxOfflineTtsVitsModelConfig(model:tokens:dataDir:)` onto `TTSEngine`; model dir = `Models/piper-uk-medium/<version>/` (`uk_UA-ukrainian_tts-medium.onnx`, `tokens.txt`, `espeak-ng-data`).
3. Voices: the model's 3 speakers + the English VITS voice from a second model dir; `rate` maps to `lengthScale` (inverse).
4. Resample the engine output to 24 kHz mono Float32 if it differs.
5. Tests (device or simulator where the framework supports it): 10 Ukrainian sentences + 10 English produce non-empty audio of plausible duration.

## Verification

- [ ] A Ukrainian sentence produces audible, intelligible speech on device
- [ ] Synthesising the same sentence twice hits the cache instead of the engine
- [ ] `unload()` releases the model (memory drops back)

## Notes

Start here rather than with the flagship model: Piper is small, documented and boring, so it proves the whole playback path before ONNX Runtime and a 100 MB model are in the picture.
