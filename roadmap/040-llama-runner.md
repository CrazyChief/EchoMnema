# T040 — Run Qwen3 GGUF on device via llama.cpp

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 032 |
| Unblocks | 041 |
| Status | `todo` |

**Objective.** A promptable ~1.1 GB LLM runs on device, loads in seconds and unloads on demand.

## Files

- Create: `BookReader/Translation/LlamaRunner.swift`
- Create: `BookReader/Translation/LlamaTranslationEngine.swift`
- Modify: `BookReader.xcodeproj` (add `llama.swift` SPM dependency)

## Steps

1. Add `mattt/llama.swift` (SPM, tracks llama.cpp releases as an XCFramework).
2. `LlamaRunner`: `load(path:ctx:)`, `generate(prompt:maxTokens:temperature:)`, `unload()`; streaming tokens via `AsyncStream<String>`.
3. Context 2 048, `temperature 0.2`, `topP 0.9` — translation wants determinism, not creativity.
4. Prompt the model with a small system preamble + the `TranslationContext`, then parse the answer (strip any preamble echo, take the first line block).
5. RAM tier: 1.7B Q4_K_M on ≥6 GB devices, 0.6B otherwise (`ProcessInfo.processInfo.physicalMemory`).

## Verification

- [ ] A 20-sentence Ukrainian passage translates on device with the 1.7B model
- [ ] Load < 6 s cold, unload returns memory (assert with `os_proc_available_memory`)
- [ ] Generation streams tokens, so the UI shows progress instead of a frozen screen

## Notes

Test on hardware only — MLX/llama GPU paths do not work in the simulator, and a 'passing' simulator run would prove nothing about the real path.
