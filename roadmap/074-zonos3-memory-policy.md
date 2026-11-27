# T074 — Memory and thermal policy for a second resident model

| | |
|---|---|
| Phase | P12 — EchoMnema narrator (ZONOS3-Mini) |
| Depends on | 071, 073 |
| Unblocks | — |
| Status | `deferred` |

**Objective.** Narration and lookahead translation coexist for an hour on a 6 GB iPhone without a memory kill, with an explicit loading order and a stated refusal path.

## Files

- Modify: `EchoMnema/Translation/LlamaTranslationEngine.swift` — load/unload ordering and the size switch
- Modify: `EchoMnema/Domain/TranslationPrefetcher.swift` — pause during synthesis bursts
- Modify: the narration engine lifecycle in `EchoMnema/Speech/` (the factory touched by T071)
- Modify: `docs/01-architecture.md` — the memory section gains the policy table
- Modify: `EchoMnemaTests/` — the refusal path is testable without a real memory warning

## Steps

1. Measure the co-residency first: Zonos 1.16 GB + `qwen3-1.7b-iq4xs` 1.01 GB + Supertonic 0.40 GB ≈ 2.6 GB before the app's own footprint. Log `phys_footprint` at load boundaries, not at idle.
2. Implement, in this order of preference, and keep only what the measurement justifies: (a) unload Supertonic whenever Zonos is the active narrator; (b) narrate with `qwen3-0.6b` (397 MB) resident and swap to 1.7B when playback pauses; (c) pause `TranslationPrefetcher` while a synthesis burst is in flight.
3. Memory-warning order: translation LLM first (already at `LlamaTranslationEngine.swift:35-41`), then any non-active narrator, and **never** the active engine mid-sentence — instead stop prefetch and let the current sentence finish.
4. Before loading Zonos, check available memory and refuse below a floor (start at 900 MB measured free) with a user-visible reason — a refusal beats a jetsam kill, which loses the reading position.
5. Soak for 60 minutes: narration with lookahead translation on, `phys_footprint` every 30 s, `ProcessInfo.thermalState` transitions, battery percentage at start and end.

## Verification

- [ ] 60 minutes of narration plus lookahead translation with zero jetsam kills on the 6 GB target device
- [ ] The footprint trace is attached to evidence and shows no upward drift after the first five minutes
- [ ] Thermal transitions are logged with the time spent in each state
- [ ] Battery drain over the hour is recorded as a percentage and compared with Supertonic's
- [ ] The low-memory refusal is exercised in a test and shows its message instead of crashing
- [ ] `docs/01-architecture.md` states the policy, so the next engine does not re-litigate it

## Notes

This is a policy decision, not a model limitation — [`../docs/11-zonos3-mini-assessment.md`](../docs/11-zonos3-mini-assessment.md) §4.4 explains why the two models collide. If T073 rejected Zonos as default, this task still matters for the opt-in path, but it may be closed unfunded.
