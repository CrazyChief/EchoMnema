# T037 — Speaking rate and voice selection

| | |
|---|---|
| Phase | P4 — TTS & playback |
| Depends on | 035 |
| Unblocks | 038, 051 |
| Status | `done` |

**Objective.** Speed 0.5–2.0× applied at sentence boundaries, and voice selection per book.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Playback controls* · *Content, localization, accessibility › English and Ukrainian UI labels*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Modify: `BookReader/Domain/PlaybackCoordinator.swift`
- Create: `BookReader/Features/Player/VoicePickerSheet.swift`

## Steps

1. Rate changes take effect from the next sentence boundary (never mid-buffer) to avoid pitch artefacts and buffer restarts.
2. Voice list grouped by engine, then by language; a language mismatch shows a `FLXBadge` warning.
3. Persist per book in `BookSettings`; global default in `@AppStorage`.
4. Switching voice re-synthesises from the current sentence onward only.

## Verification

- [x] 0.5× and 2.0× both sound correct and keep the highlight in sync
- [x] Switching voice mid-chapter does not restart the chapter
- [x] Picking a Ukrainian voice for an English book shows the mismatch badge
- [x] Matches `design/index.html` › Components and states › Playback controls — same order, same states, tonal separation without borders

## Notes

Rate changes must also invalidate the audio cache key (rate is part of `hash(text+voice+engine+rate)`), otherwise 2× playback serves 1× buffers.

Verification output: [`037-rate-and-voice.txt`](../docs/evidence/037-rate-and-voice.txt).

Screens: [`037-rate-0.5x.png`](../docs/evidence/037-rate-0.5x.png),
[`037-rate-2x.png`](../docs/evidence/037-rate-2x.png),
[`037-voice-mismatch.png`](../docs/evidence/037-voice-mismatch.png),
[`037-voice-before.png`](../docs/evidence/037-voice-before.png),
[`037-voice-after.png`](../docs/evidence/037-voice-after.png).
Device WAVs: [`037-rate-audio/`](../docs/evidence/037-rate-audio/).
