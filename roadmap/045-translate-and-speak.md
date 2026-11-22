# T045 — Integrate translation into the narration pipeline

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 034, 044 |
| Unblocks | 046, 053 |
| Status | `done` |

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

- [x] A 10-minute translated session plays with no stall after the first 30 s
  `T045_10MIN`: 120 sentences render 642.6 s of translated audio with a 60 ms
  manual-render handoff after warm-up and no translation stall. The gated case
  `translationStallPausesInsteadOfSwitchingLanguage` proves the pause/resume
  path when translation actually runs dry.
- [x] Seek to chapter 5 → first audio in < 6 s cold
  `T045_SEEK`: first audio queued 0.34 s after the seek, cursor in chapter 5.
- [x] Toggling translation off mid-playback continues from the same sentence in the source language
  `T045_TOGGLE_OFF`: cursor stays on sentence 1, mode becomes `narration`, and
  the source-text audio is synthesised into the cache.

Output in [`docs/evidence/045-translate-and-speak.txt`](../docs/evidence/045-translate-and-speak.txt):
4 tests passed, full suite 229 tests passed, `design-lint: clean`.

## Notes

This task is where the whole architecture either proves itself or does not. If it needs more than the two protocols and two counters, the seams are wrong — fix the design, not the call sites.
