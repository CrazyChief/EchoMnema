# T040 — Run Qwen3 GGUF on device via llama.cpp

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 032 |
| Unblocks | 041 |
| Status | `done` |

**Objective.** A promptable LLM of ≈1 GB runs on device, loads in seconds and unloads on demand — Qwen3-1.7B IQ4_XS is 964 MB measured (`docs/00-analysis.md` §2.3), not estimated.

## Files

- Create: `BookReader/Translation/LlamaRunner.swift`
- Create: `BookReader/Translation/LlamaTranslationEngine.swift`
- Test: `BookReaderTests/LlamaRunnerTests.swift`
- Modify: `BookReader.xcodeproj` (add `llama.swift` SPM dependency)
- Modify: `BookReader/App/RootTabView.swift` (DEBUG streaming harness)
- Modify: `BookReader/Models/ModelRegistry.swift` (`ramClass` callable off the main actor)

## Steps

1. Add `mattt/llama.swift` (SPM, tracks llama.cpp releases as an XCFramework).
2. `LlamaRunner`: `load(path:ctx:)`, `generate(prompt:maxTokens:temperature:)`, `unload()`; streaming tokens via `AsyncStream<String>`.
3. Context 2 048, `temperature 0.2`, `topP 0.9` — translation wants determinism, not creativity.
4. Prompt the model with a small system preamble + the `TranslationContext`, then parse the answer (strip any preamble echo, take the first line block).
5. RAM tier by measured footprint against `ProcessInfo.processInfo.physicalMemory`: Qwen3-1.7B IQ4_XS (964 MB) only on ≥ 8 GB devices (and only alongside Piper, not Supertonic); Qwen3-0.6B (~0.4 GB) on 6 GB devices. Record the actual `os_proc_available_memory` at load.

## Verification

- [x] A 20-sentence Ukrainian passage translates on device with the 1.7B model
  `twentySentencePassageTranslatesAndUnloadReturnsMemory` runs the real Qwen3-1.7B IQ4_XS (1 010 383 424 B, manifest SHA-256) through `LlamaTranslationEngine.translate` on the physical iPhone 14: 20/20 non-empty English lines in 35.2 s, one prompt per sentence with shared context. Raw output in [`docs/evidence/040-llama.txt`](../docs/evidence/040-llama.txt). The connected iPhone is 6 GB, so the production tier selects 0.6B there; the 1.7B path is exercised explicitly and `recommendedModelID` is unit-tested for 6 GB and 8 GB (+Supertonic). Quality is T046's gate; one line (#14) is transliterated.
- [x] Load < 6 s cold, unload returns memory (assert with `os_proc_available_memory`)
  Real load **0.224 s**; `os_proc_available_memory` goes from **2 872 227 040** at load to **3 154 081 832** after `unload()`, i.e. **281 854 792 bytes** returned. The test asserts both bounds. GPU offload is 0 because Metal's first-load kernel compilation measured 11.6 s and broke the budget; CPU load is 0.22 s. Output in [`docs/evidence/040-llama.txt`](../docs/evidence/040-llama.txt).
- [x] Generation streams tokens, so the UI shows progress instead of a frozen screen
  The device stream delivered **22 tokens**, first at **1.175 s**, complete at **2.1 s**; the test asserts the first token arrives before the end. The DEBUG harness renders the growing line and a sentence bar: [`040-token-stream.png`](../docs/evidence/040-token-stream.png) shows `1/20` and the partial token `The`; [`040-streaming.png`](../docs/evidence/040-streaming.png) shows `3/20` with three finished lines.

## Notes

Test on hardware only — MLX/llama GPU paths do not work in the simulator, and a 'passing' simulator run would prove nothing about the real path.

`llama.swift` is pinned to `2.10446.0`, the last release whose XCFramework still has an iOS Simulator slice (upstream removed it on 2026-08-17). Without the pin, the ordinary simulator suite cannot link, and the device slice is still a 2026 llama.cpp that knows Qwen3. The runner uses CPU decoding; the Metal kernel compilation on first load is slower than the 6 s budget.
