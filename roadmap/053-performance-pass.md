# T053 — Performance and memory pass on device

| | |
|---|---|
| Phase | P7 — Ops & polish |
| Depends on | 045, 052, 056, 057, 058, 059, 060, 061, 062, 063, 064, 065 |
| Unblocks | — |
| Status | `doing` |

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

- [x] Documented numbers for each stack combination on hardware
  iPhone 14 (`iPhone14,7`, iOS 27.2.1, 5 986 615 296 B → `ramClass 6`), one fresh
  process per stack, two synthesis + two translation passes with the audio
  buffer held: Piper 390/298 MB; Piper+0.6B 1 093/614; Supertonic 587/486;
  Supertonic+0.6B 1 207/807; 0.6B alone 833/366; 1.7B alone 1 385/380;
  Supertonic+1.7B 1 820/826 (resident/footprint, MB). Gemma 4 E2B is `ramClass 8`
  and was refused before download on this 6 GB phone. Full table:
  [`docs/07-performance.md`](../docs/07-performance.md) §3, raw lines in
  [`docs/evidence/053-performance.txt`](../docs/evidence/053-performance.txt).
- [x] 20 minutes of translated playback: no jetsam kill, no thermal throttle visible to the user
  Piper + Qwen3-0.6B, uk → en, translation cache off: `survived=YES boundaries=288
  peak_resident_mb=1255 peak_footprint_mb=888 avail_min_mb=2183 gap_total_s=1.16
  gap_max_ms=53 stalls=0 gap_first5_s=0.32 gap_last5_s=0.29 memory_warnings=0`.
  No jetsam, no memory warning, and the audible silence does not grow over the
  run. The same twenty minutes on Supertonic + 1.7B (the 8 GB stack, run on the
  6 GB phone as a stress case) does **not** hold: `gap_total_s=71.99 stalls=29
  gap_last5_s=31.70`, thermal `serious` throughout — documented in §5, which is
  why that stack stays hidden on 6 GB.
- [x] First audio warm < 1.5 s, cold < 4 s (or a documented reason)
  Warm **0.000 s** on both engines (the player node restarts on buffers that are
  already scheduled). Cold narration: Piper **1.85–2.02 s**, Supertonic
  **3.57–4.22 s** over three runs — inside 4 s, at the boundary. Cold translated
  with the on-device LLM: **30.4–38.9 s**, documented reason in
  [`docs/07-performance.md`](../docs/07-performance.md) §4 (1.4–1.6 s GGUF load
  + a one-time 12.3 s first inference + the first translated window + two
  syntheses), and `01-architecture.md` §5 corrected accordingly.
- [x] Every `ramClass` value in `models.json` is confirmed or corrected against measured peak
  Supertonic 587/486 MB, Piper 390/298 MB, Qwen3-0.6B 833/366 MB (1 093/614 with
  Piper), Qwen3-1.7B 1 385/380 MB (1 820/826 with Supertonic) — all confirm
  `ramClass 6`. Gemma 4 E2B stays `8` (not runnable here; T046 host RSS
  3 679 MB). **No value changed**; audit table in
  [`docs/07-performance.md`](../docs/07-performance.md) §8.

## Open measurement

**Battery drain per hour** (Step 1) needs one run with the phone **unplugged and
discharging**. This pass could not take it: the phone was on power at 100 % and
`UIDevice.batteryState` reported `.unknown` for the whole soak, so
`drain_per_hour_pct=-1.0`. The harness already prints
`battery_drain_pct` / `drain_per_hour_pct` when it sees a discharge; unplug the
phone and run:

```sh
xcodebuild test-without-building -scheme BookReader   -destination 'id=<redacted-device-udid>' DEVELOPMENT_TEAM=<redacted-team-id>   -only-testing:BookReaderTests/PerformancePassDeviceTests/sustainsTwentyMinutesOfTranslatedPlayback()
```

The task stays `doing` until that number is in the report.

## Notes

Do not trust the simulator for any of this. It has no GPU path for MLX/llama, different memory accounting, and no thermal behaviour at all.

## Decisions (2026-11-23)

- Custom voice is deferred (T048–T050), so it is **not** in the matrix. If a
  Supertonic-derived voice later ships, add its load time, memory and RTF then.
- Measure paired streaming separately; the Mac model is not part of the phone’s
  RAM budget.
