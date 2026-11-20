# T044 — Translation display modes and the translate toggle

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 042 |
| Unblocks | 045, 051 |
| Status | `todo` |

**Objective.** Three reading modes: translated only, interleaved, original with tap-to-translate.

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

## Notes

In translated mode the highlight must follow the **translated** sentence, while progress still points at the original `SentenceID` — keep one identity, two renderings.
