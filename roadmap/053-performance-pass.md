# T053 — Performance and memory pass on device

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 045, 050 |
| Unblocks | — |
| Status | `todo` |

**Objective.** The app meets the targets in docs/01-architecture.md §5 on real hardware, or the targets are corrected with evidence.

## Files

- Create: `docs/07-performance.md`
- Modify: wherever the measurements demand

## Steps

1. Measure on the oldest supported device: first-audio latency (warm/cold), sentence-boundary gaps, peak and steady memory for each engine combination, thermal behaviour over 20 minutes, battery drain per hour.
2. Verify `didReceiveMemoryWarning` unloads the LLM before the OS kills the app.
3. Measure translation throughput vs speaking rate for each engine and tier.
4. Record everything in `docs/07-performance.md`; fix what misses the target, adjust what cannot.

## Verification

- [ ] Documented numbers for each stack combination on hardware
- [ ] 20 minutes of translated playback: no jetsam kill, no thermal throttle visible to the user
- [ ] First audio warm < 1.5 s, cold < 4 s (or a documented reason)

## Notes

Do not trust the simulator for any of this. It has no GPU path for MLX/llama, different memory accounting, and no thermal behaviour at all.
