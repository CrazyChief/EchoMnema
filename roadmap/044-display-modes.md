# T044 — Translation display modes and the translate toggle

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 042 |
| Unblocks | 045, 051 |
| Status | `done` |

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

- [x] All three modes render correctly and persist per book
  `displayModePersistsPerBook` reopens the store and reads `translated` and
  `original` back from two books; nil resolves to `interleaved`. Screenshots:
  [translated](../docs/evidence/044-translated.png),
  [interleaved](../docs/evidence/044-interleaved.png),
  [original with tap](../docs/evidence/044-original.png).
- [x] Target list never offers a language the voice cannot speak
  `targetLanguagesAreLimitedByTheNarrationModel`: Supertonic 3 → both languages
  minus the source, `piper-en-medium` → `en`, `piper-uk-medium` → `uk`, and a
  Ukrainian book on the Ukrainian-only voice has no target. The settings sheet
  shows only Ukrainian for an English book on Supertonic 3
  ([screenshot](../docs/evidence/044-settings.png)).
- [x] Apple engine + prompt set shows the "this engine does not support extra instructions" notice
  The prompt field is disabled and the inline copy is visible with engine
  `apple` and a saved prompt ([screenshot](../docs/evidence/044-settings.png));
  `TranslationEngineSupport.supportsPrompt("apple") == false`.
- [x] Matches `design/index.html` › Product screen blueprints › Reader — same order, same states, tonal separation without borders
  Minimal top bar → chapter text → docked chapter control. The three states use
  `mutedForeground`, `accent` and the existing 12 % emerald sentence highlight;
  no border or stroke was added.

Output in [`docs/evidence/044-display-modes.txt`](../docs/evidence/044-display-modes.txt):
3 new tests passed, full suite 225 tests passed, `design-lint: clean`.

## Notes

In translated mode the highlight must follow the **translated** sentence, while progress still points at the original `SentenceID` — keep one identity, two renderings.

`TranslatedParagraphView` swaps the display string but never the `SentenceID`, so
the active highlight, tap-seek and persisted progress all keep the source
identity. `TranslationSettingsSheet` replaces the prompt-only sheet from T043:
it owns the three modes, the RK7-filtered target picker and the same prompt
invalidation (toast + cache drop) that T043 shipped. The display runs on the
T042 prefetcher, so Apple still batches and Qwen still gets prompt context.

