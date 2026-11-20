# T025 — Render a chapter as tappable, highlightable sentences

| | |
|---|---|
| Phase | P3 — Reader |
| Depends on | 016 |
| Unblocks | 026, 027, 029 |
| Status | `todo` |

**Objective.** A chapter renders as readable prose where every sentence is an addressable, tappable view.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Reader* · *Components and states › Sentence highlight*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/ReaderView.swift`
- Create: `BookReader/Features/Reader/SentenceFlowLayout.swift`
- Create: `BookReader/Features/Reader/ParagraphView.swift`
- Test: `BookReaderTests/SentenceFlowLayoutTests.swift`

## Steps

1. Custom `Layout` (`SentenceFlowLayout`) that flows child sentence views like inline text — required because a single `Text` cannot carry per-sentence backgrounds or taps.
2. One `Text` per sentence, `.font(.system(size: FLXReading.size, design: .serif))`, `lineSpacing` from the setting; paragraph spacing 16; max measure 640 pt.
3. Tap on a sentence → emits `SentenceID` to the coordinator (seek); long-press → copy.
4. Wrap each paragraph in a `LazyVStack` so a 5 000-sentence chapter does not build every view.

## Verification

- [ ] A 5 000-sentence chapter scrolls at 60 fps on device
- [ ] Tapping any sentence reports the correct `SentenceID` (unit test on the layout returns the right child index for a point)
- [ ] No text is clipped at the largest reading size
- [ ] Matches `design/index.html` › Product screen blueprints › Reader — same order, same states, tonal separation without borders

## Notes

`Text` concatenation (`Text + Text`) cannot have per-sentence hit targets or backgrounds — that is exactly why the custom flow layout exists. Do not 'simplify' back to one `Text`; the highlight and tap-to-seek requirements die with it.
