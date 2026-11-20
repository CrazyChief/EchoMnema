# T045 — Integrate translation into the narration pipeline

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 034, 044 |
| Unblocks | 046, 053 |
| Status | `todo` |

**Objective.** Translate-and-read runs as one continuous stream: translate ahead, speak the translation, cursor advances — R4 + R13.

## Files

- Create: `BookReader/Domain/NarrationPipeline.swift`
- Modify: `BookReader/Domain/PlaybackCoordinator.swift`

## Steps

1. `step()` per mode: `narration` = text → audio; `translatedNarration` = `prefetcher.awaitNext(cursor)` → audio; both share the queue and timeline.
2. Low-water behaviour: pause playback and show "translating…" in the player bar rather than switching language mid-sentence.
3. Any seek/pause/stop cancels TTS + translation via the generation counters (tasks 034, 042).
4. Audio cache key includes the translation, so a re-listen needs no engine work at all.

## Verification

- [ ] A 10-minute translated session plays with no stall after the first 30 s
- [ ] Seek to chapter 5 → first audio in < 6 s cold
- [ ] Toggling translation off mid-playback continues from the same sentence in the source language

## Notes

This task is where the whole architecture either proves itself or does not. If it needs more than the two protocols and two counters, the seams are wrong — fix the design, not the call sites.
