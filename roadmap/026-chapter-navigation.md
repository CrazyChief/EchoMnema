# T026 — Chapter list, next/previous chapter, jump

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 025 |
| Unblocks | 028 |
| Status | `todo` |

**Objective.** The reader can move between chapters and open at any chapter or sentence.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Components and states › Lists and chapter rows* · *Product screen blueprints › Reader*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/ChapterListSheet.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`

## Steps

1. `FLXList` + `FLXItem` per chapter with a completion dot and word count.
2. Toolbar: chapter title (tap → sheet), "A a" typography button, overflow (book settings, translate toggle).
3. Next/previous chapter buttons in the player bar long-press menu.
4. Opening the reader accepts an optional `startAt: SentenceID?`.

## Verification

- [ ] Jumping to chapter 7 scrolls so the first sentence sits 35 % from the top
- [ ] Chapter sheet highlights the current chapter
- [ ] Back to library restores the grid scroll position
- [ ] Matches `design/index.html` › Components and states › Lists and chapter rows — same order, same states, tonal separation without borders

## Notes

Chapter jumps must cancel in-flight TTS/translation first (task 034/042). Otherwise queued audio from the old chapter plays over the new one.
