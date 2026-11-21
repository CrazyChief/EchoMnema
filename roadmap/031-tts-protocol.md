# T031 — Define TTSEngine and a fake engine

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 030 |
| Unblocks | 032, 039 |
| Status | `done` |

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

- [x] `xcodebuild test -only-testing:BookReaderTests/TTSEngineContractTests` passes
  `xcodebuild test -only-testing:BookReaderTests/TTSEngineContractTests` → **7 tests in 1 suite passed**, `TEST SUCCEEDED`. Covers idempotent `load`, `.notLoaded` before load and after unload, unknown-voice rejection, deterministic proportional sine output, and the fake's `en`/`uk` voices.
- [x] The whole narration pipeline can run headless with the fake engine
  `narrationPipelineRunsHeadlessWithFakeEngine` splits a chapter with `SentenceSegmenter`, synthesises every sentence through `FakeTTSEngine`, converts sample counts to `PlaybackTimeline` durations, advances a 0.05 s clock and drives `HighlightController` to the last sentence — no model, audio graph or device.
  Full suite: **134 tests in 22 suites passed**, `TEST SUCCEEDED`; `Scripts/design-lint.sh` → `design-lint: clean`.

## Notes

Write the fake before any real engine. Every pipeline bug you would otherwise blame on ONNX is actually a queue/timeline bug, and the fake finds it in seconds.
