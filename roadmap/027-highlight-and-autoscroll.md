# T027 — Active-sentence highlight, autoscroll, follow mode

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | 028, 030 |
| Status | `done` |

**Objective.** The spoken sentence is visibly marked and the view follows it, and the user can break out of follow mode.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Sentence highlight* · *Foundations and tokens › Motion*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/HighlightController.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`

## Steps

1. Active sentence: `primary.opacity(0.12)` background, radius 8, `.flxShadow(.glowStrong)` on a 3 pt leading marker — text colour unchanged (`foreground`).
2. `ScrollViewReader` scrolls so the active sentence lands at 35 % of viewport height; 320 ms `easeOut`.
3. Any manual drag sets `followMode = false` and shows a "Follow" ghost pill; tapping it re-enables and jumps to the active sentence.
4. Respect `accessibilityReduceMotion`: jump instead of animate.

## Verification

- [x] Highlight advances in lockstep with the audio over a 5-minute passage
  `BOOKREADER_FOLLOW_DEMO` fed 375 sentence boundaries over **313.01 s** (5 m 13 s) to the same `activeSentence` inlet playback will use. The raw boundary log is [`027-follow-boundaries.txt`](../docs/evidence/027-follow-boundaries.txt); [`027-follow-end.png`](../docs/evidence/027-follow-end.png) is the final sentence held on the 35 % line after the run. TTS does not exist until T033–T036, so this is the boundary stream, not synthesised audio.
- [x] Manual scroll does not fight the autoscroll (no jitter)
  A real simulator drag while boundaries continued set follow off; the view stayed where the drag left it and the next boundaries only moved the highlight, not the viewport ([`027-follow-pill.png`](../docs/evidence/027-follow-pill.png)). Scroll is invoked only from `onChange(of: sentence)`, and `reveal`/the follow task re-check `followMode` after each suspension.
- [x] Follow pill reappears only while follow mode is off and playback is running
  The pill appeared after the drag and remained while boundaries kept arriving; tapping it hid the pill, jumped to the spoken sentence and resumed following ([`027-follow-resumed.png`](../docs/evidence/027-follow-resumed.png)). `HighlightControllerTests` covers the state pair, including hiding the pill when the sentence becomes nil.
- [x] Matches `design/index.html` › Components and states › Sentence highlight — same order, same states, tonal separation without borders
  [`027-active-sentence.png`](../docs/evidence/027-active-sentence.png): unchanged `foreground` text on `primary.opacity(0.12)`, radius 8, 3 pt leading marker with `.flxShadow(.glowStrong)`, no border. `Scripts/design-lint.sh` → `design-lint: clean`; full suite → **115 tests in 18 suites passed**, `TEST SUCCEEDED`.

## Notes

Never scroll on every audio buffer callback — only on sentence boundaries, or the view will thrash at 24 kHz.

Verification exposed a prerequisite bug: every importer reset sentence indices per paragraph, so `SentenceID.chapter + index` collided and the reader highlighted every paragraph's first sentence. All three importers now carry one running index per chapter; uniqueness tests were added.
