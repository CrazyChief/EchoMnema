# T028 — Persist and resume exact position

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 026, 027 |
| Unblocks | — |
| Status | `todo` |

**Objective.** Killing the app mid-sentence resumes at the same sentence, within half a second.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product and experience principles › Sentence-level continuity*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Domain/ProgressStore.swift`
- Modify: `BookReader/Features/Library/BookDetailView.swift`
- Test: `BookReaderTests/ProgressTests.swift`

## Steps

1. Write `(chapterIndex, sentenceIndex, audioOffset)` after every sentence boundary, on pause, and on `scenePhase == .background`.
2. Resume prompt when progress exists: primary "Continue from 24%", secondary "Start over".
3. Progress ring = `sentencesSpoken / totalSentences`; `finished` when the last sentence completes.
4. Tests: simulate advance → background → reload container → assert the same position.

## Verification

- [ ] Force-quit mid-sentence → relaunch → Continue resumes the same sentence (±0.5 s offset)
- [ ] Progress survives purging the audio cache
- [ ] Progress survives a re-import of the identical file
- [ ] Matches `design/index.html` › Product and experience principles › Sentence-level continuity — same order, same states, tonal separation without borders

## Notes

Persist on the background notification, not only on pause — a swipe-up kill never calls `pause()`, and losing 20 minutes of position is the most annoying possible bug in this app.
