# T044 — Translation display modes and the translate toggle

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 042 |
| Unblocks | 045, 051 |
| Status | `todo` |

**Objective.** Three reading modes: translated only, interleaved, original with tap-to-translate.

## Design contract

**Visual source of truth:** [`../design/index.html`](../design/index.html) — open it before writing any view. **Implementation half:** [`../docs/03-design-spec.md`](../docs/03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.

- **Read in the reference:** *Product screen blueprints › Reader* · *Components and states › Sentence highlight*
- **Tokens only.** No literal colours, spacing or radii; the theme is applied once at the root (`03-design-spec.md` §3).
- **Three rules:** no borders · one emerald fill per viewport · the book is the interface.
- **Banned** (§8.1): `.outline` variant · `Color(red:` · hand-set `.font(.system(` outside `FLXReading` · manual `.shadow(` or `.overlay(…stroke`. The design-lint build step fails on these.

## Files

- Create: `BookReader/Features/Reader/TranslatedParagraphView.swift`
- Modify: `BookReader/Features/Reader/ReaderView.swift`
- Create: `BookReader/Features/Reader/TranslationSettingsSheet.swift`

## Steps

1. `FLXSegmentedControl` with the three modes; persisted per book.
2. Translated-only: translated sentence is the body text; interleaved: original in `mutedForeground` above the translation; original-with-tap: translation appears under the tapped sentence with a subtle `accent` background.
3. Target-language picker lists only languages supported by the active TTS model (RK7).
4. When the active engine cannot accept `extraPrompt`, the prompt field is disabled with an inline explanation.

## Verification

- [ ] All three modes render correctly and persist per book
- [ ] Target list never offers a language the voice cannot speak
- [ ] Apple engine + prompt set shows the "this engine does not support extra instructions" notice
- [ ] Matches `design/index.html` › Product screen blueprints › Reader — same order, same states, tonal separation without borders

## Notes

In translated mode the highlight must follow the **translated** sentence, while progress still points at the original `SentenceID` — keep one identity, two renderings.
