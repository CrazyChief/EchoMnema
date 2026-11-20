# T027 — Active-sentence highlight, autoscroll, follow mode

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | 028, 030 |
| Status | `todo` |

**Objective.** The spoken sentence is visibly marked and the view follows it, and the user can break out of follow mode.

## Files

- Create: `BookReader/Features/Reader/HighlightController.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`

## Steps

1. Active sentence: `primary.opacity(0.12)` background, radius 8, `.flxShadow(.glowStrong)` on a 3 pt leading marker — text colour unchanged (`foreground`).
2. `ScrollViewReader` scrolls so the active sentence lands at 35 % of viewport height; 320 ms `easeOut`.
3. Any manual drag sets `followMode = false` and shows a "Follow" ghost pill; tapping it re-enables and jumps to the active sentence.
4. Respect `accessibilityReduceMotion`: jump instead of animate.

## Verification

- [ ] Highlight advances in lockstep with the audio over a 5-minute passage
- [ ] Manual scroll does not fight the autoscroll (no jitter)
- [ ] Follow pill reappears only while follow mode is off and playback is running

## Notes

Never scroll on every audio buffer callback — only on sentence boundaries, or the view will thrash at 24 kHz.
