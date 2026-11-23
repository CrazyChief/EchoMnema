# T053 — Performance and memory pass on device

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 045, 052, 056, 057, 058, 059, 060, 061, 062, 063, 064, 065 |
| Unblocks | — |
| Status | `todo` |

**Objective.** The app meets the targets in docs/01-architecture.md §5 on real hardware, or the targets are corrected with evidence.

## Files

- Create: `docs/07-performance.md`
- Modify: wherever the measurements demand

## Steps

1. Measure on the oldest supported device: first-audio latency (warm/cold), sentence-boundary gaps, peak and steady memory for each engine combination, thermal behaviour over 20 minutes, battery drain per hour.
2. Measure each combination against the RAM envelope in `docs/00-analysis.md` §2.3b: Supertonic + Qwen3-1.7B on 8 GB, Piper + Qwen3-0.6B on 6 GB, and the quality tier alone on 8 GB.
3. Verify `didReceiveMemoryWarning` unloads the LLM before the OS kills the app.
4. Measure translation throughput vs speaking rate for each engine and tier.
5. Record everything in `docs/07-performance.md`; fix what misses the target, adjust what cannot.

## Verification

- [ ] Documented numbers for each stack combination on hardware
- [ ] 20 minutes of translated playback: no jetsam kill, no thermal throttle visible to the user
- [ ] First audio warm < 1.5 s, cold < 4 s (or a documented reason)
- [ ] Every `ramClass` value in `models.json` is confirmed or corrected against measured peak

## Notes

Do not trust the simulator for any of this. It has no GPU path for MLX/llama, different memory accounting, and no thermal behaviour at all.

## Decisions (2026-11-23)

- Custom voice is deferred (T048–T050), so it is **not** in the matrix. If a
  Supertonic-derived voice later ships, add its load time, memory and RTF then.
- Measure paired streaming separately; the Mac model is not part of the phone’s
  RAM budget.
