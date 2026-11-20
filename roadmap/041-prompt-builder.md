# T041 — Build the translation prompt and glossary

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 040 |
| Unblocks | 042 |
| Status | `todo` |

**Objective.** The extra prompt (R14) plus context produce measurably better translations than a bare sentence.

## Files

- Create: `BookReader/Translation/TranslationPrompt.swift`
- Test: `BookReaderTests/TranslationPromptTests.swift`

## Steps

1. `build(context:)` composes: role line, target language, book title/author, chapter title, previous 2–3 source sentences as "for context only, do not translate", glossary lines (`term → переклад`), the user's `extraPrompt`, then the sentence to translate, and a hard instruction to output only the translation.
2. Trim the context window to fit ~800 tokens: drop the oldest context sentences first, never the `extraPrompt`.
3. `promptHash` = sha256 of the assembled prompt skeleton (engine + prompt + glossary + target) → part of the cache key.
4. Tests: golden-string tests for a few contexts; token-budget trimming; `extraPrompt` always present.

## Verification

- [ ] Golden tests pass; a 3-sentence context never exceeds the budget
- [ ] Changing `extraPrompt` changes `promptHash`
- [ ] The prompt never leaks the previous sentences into the output (assert on prompt structure, not model output)

## Notes

Ask for the translation only, and tell the model the context is not to be translated — otherwise small models translate the context too and you get three sentences back for one.
