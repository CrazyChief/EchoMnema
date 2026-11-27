# T071 — `Zonos3Engine`: narrate through the C surface

| | |
|---|---|
| Phase | P12 — EchoMnema narrator (ZONOS3-Mini) |
| Depends on | 070 |
| Unblocks | 073, 074 |
| Status | `deferred` |

**Objective.** A book narrates on device through the existing `SynthesisQueue` at the app's 24 kHz, streaming, cancellable, unloadable — with no change to playback, cache or reader code.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html). This task adds no view; the engine appears in *Settings and storage* automatically once T072 adds its manifest row.

## Files

- Create: `EchoMnema/Speech/Zonos3Engine.swift`
- Create: `EchoMnema/Speech/Resampler.swift` — vDSP 44.1 → 24 kHz
- Modify: `EchoMnema/Support/EchoMnema-Bridging-Header.h` — import `zonos3_c.h`
- Modify: the engine factory in `EchoMnema/Speech/` that maps an active model row to a `TTSEngine` (find it with `grep -rn "SupertonicEngine(" EchoMnema`); add the third case
- Create: `EchoMnemaTests/Zonos3EngineTests.swift` — plumbing only

## Steps

1. `static var engineID: String { "zonos3" }`, `requiresModelID = "zonos3-mini"`, `voices()` read from the installed voice pack.
2. `load(progress:)`: resolve the install root through `ModelRegistry`, open `backbone-ptq.gguf` and `zac-keep2.gguf` with GPU enabled, and read the selected voice's `embedding.npy`. Never open `spk-encoder.gguf` unless synthesising a *new* embedding — it is 45 MB of work we do not need per launch.
3. `synthesize`: build the prompt from text + speaker embedding + three condition buckets derived from the `rate` argument, stream prefix windows, decode frames, return one `[Float]` per sentence. Sentence granularity is deliberate: `AudioCache` keys and the highlight cursor are per sentence.
4. **Sample rate.** Zonos emits 44.1 kHz; the whole app is 24 kHz (`TTSEngine.swift:26`, `AudioGraph.swift:69`, `AudioCache.swift:138` and the read guard at `AudioCache.swift:166`). Resample in `Resampler` (441/240 polyphase via `vDSP_desamp` + a small anti-alias filter) and unit-test that a 1 kHz tone stays at 1 kHz and the length ratio is 240/441 within one sample.
5. **Determinism.** Sampling is stochastic (temperature 0.75, top-k 80, top-p 0.69). Derive the seed as SHA-256 of `bookID + voiceID` and pass it per sentence, so timbre and delivery stay stable across a book instead of drifting sentence to sentence.
6. **Cancellation.** Cancel stops generation and flushes the decoder; the queue's generation counter already discards late audio — verify it does, don't assume it.
7. `unload()` frees the model and decoder and is safe to call twice. Follow the memory-warning pattern in `LlamaTranslationEngine.swift:35-41`.
8. **Ukrainian.** There is no NeMo normaliser for `uk`, so `NarrationTextNormalizer` and `NumberSpeller` run before the prompt — the same stage the other engines use, not a Zonos-specific path.

## Verification

- [ ] A 20-sentence Ukrainian chapter narrates end to end with no audible seam at sentence boundaries
- [ ] Real-time factor on the target iPhone is ≤ 0.5 for that chapter with the UI responsive, measured with signposts and written into evidence
- [ ] First audio arrives ≤ 300 ms after the prompt completes
- [ ] Cancelling mid-sentence leaves no audio in the queue and no wedged state (ten repeats)
- [ ] In airplane mode the chapter narrates fully with no network
- [ ] Peak resident memory stays under 1.6 GB with the translation LLM unloaded
- [ ] `xcodebuild test -scheme EchoMnema` passes; the engine test is skipped on simulator with the reason printed

## Notes

This is the first engine whose native rate differs from the pipeline's; resampling at the boundary is a deliberate choice, and native 44.1 kHz is FI-10 in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md). Voice design, emotion and accent controls (`steer.gguf`) are out of scope. No UI work: a voice picker beyond the manifest voices is not part of this task.
