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
  `BOOKREADER_FOLLOW_AUDIO` spoke the chapter with `AVSpeechSynthesizer` and emitted a `SentenceID` from each real utterance start: **175 unique, monotonic boundaries, 0:0 → 0:174, 0.41 s → 299.64 s**, gaps 1.49–1.90 s. Raw log: [`027-audio-boundaries.txt`](../docs/evidence/027-audio-boundaries.txt). [`027-audio-5min.png`](../docs/evidence/027-audio-5min.png) is the final boundary held on the 35 % line after five minutes of speech.
- [x] Manual scroll does not fight the autoscroll (no jitter)
  A real simulator drag while boundaries continued set follow off; the view stayed where the drag left it and the next boundaries only moved the highlight, not the viewport ([`027-follow-pill.png`](../docs/evidence/027-follow-pill.png)). Scroll is invoked only from `onChange(of: sentence)`, and `reveal`/the follow task re-check `followMode` after each suspension.
- [x] Follow pill reappears only while follow mode is off and playback is running
  The pill appeared after a drag during speech and stayed while boundaries arrived ([`027-follow-pill.png`](../docs/evidence/027-follow-pill.png)); tapping it hid the pill, jumped to the spoken sentence and resumed following ([`027-follow-resumed.png`](../docs/evidence/027-follow-resumed.png)). After speech stopped with the active sentence still current, the pill was gone ([`027-follow-paused.png`](../docs/evidence/027-follow-paused.png)) because `HighlightController.showsFollowPill` now requires `isPlaying`; the unit test covers playing, paused and nil-sentence states.
- [x] Matches `design/index.html` › Components and states › Sentence highlight — same order, same states, tonal separation without borders
  [`027-audio-5min.png`](../docs/evidence/027-audio-5min.png): unchanged `foreground` text on `primary.opacity(0.12)`, radius 8, 3 pt leading marker with `.flxShadow(.glowStrong)`, no border. `Scripts/design-lint.sh` → `design-lint: clean`; full suite → **115 tests in 18 suites passed**, `TEST SUCCEEDED`.

## Notes

Never scroll on every audio buffer callback — only on sentence boundaries, or the view will thrash at 24 kHz.

Verification exposed a prerequisite bug: every importer reset sentence indices per paragraph, so `SentenceID.chapter + index` collided and the reader highlighted every paragraph's first sentence. All three importers now carry one running index per chapter; uniqueness tests were added.
