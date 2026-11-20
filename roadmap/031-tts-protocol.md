# T031 — Define TTSEngine and a fake engine

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 030 |
| Unblocks | 032, 039 |
| Status | `todo` |

**Objective.** Every TTS engine plugs into one protocol, and the pipeline is testable without any model.

## Files

- Create: `BookReader/Speech/TTSEngine.swift`
- Create: `BookReader/Speech/FakeTTSEngine.swift`
- Test: `BookReaderTests/TTSEngineContractTests.swift`

## Steps

1. Protocol exactly as in docs/01-architecture.md §6: `load`, `unload`, `voices()`, `synthesize(_:voice:rate:) -> [Float]` (24 kHz mono).
2. `FakeTTSEngine` returns a deterministic sine burst whose length is proportional to the text length — enough to drive the pipeline, the timeline and the UI.
3. Contract tests: `load` is idempotent, `synthesize` before `load` throws `.notLoaded`, `unload` frees the model.

## Verification

- [ ] `xcodebuild test -only-testing:BookReaderTests/TTSEngineContractTests` passes
- [ ] The whole narration pipeline can run headless with the fake engine

## Notes

Write the fake before any real engine. Every pipeline bug you would otherwise blame on ONNX is actually a queue/timeline bug, and the fake finds it in seconds.
