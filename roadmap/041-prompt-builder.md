# T041 — Build the translation prompt and glossary

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 040 |
| Unblocks | 042 |
| Status | `done` |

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

- [x] Golden tests pass; a 3-sentence context never exceeds the budget
  `fullContextMatchesGoldenPrompt` and `minimalContextMatchesGoldenPrompt` compare the whole assembled prompt against a golden string. `aTypicalThreeSentenceContextFitsTheBudget` prints **230/800 estimated tokens with 3 context sentences**; `oldestSentencesAreDroppedToStayInsideTheBudget` shrinks three oversized sentences to **1 kept, 555/800 tokens**. Both use the same estimator the builder trims with. Output in [`docs/evidence/041-prompt.txt`](../docs/evidence/041-prompt.txt).
- [x] Changing `extraPrompt` changes `promptHash`
  `promptHashTracksTheSkeletonNotTheSentence` asserts a stable hash for identical skeletons and a different 64-hex hash for a changed extra prompt, glossary, target language and engine. Real run: `hash_base=06f65aac…d96b hash_changed=b6566b37…d121`.
- [x] The prompt never leaks the previous sentences into the output (assert on prompt structure, not model output)
  `previousSentencesStayBeforeTheSentenceToTranslate` splits the prompt at `Sentence to translate:` and asserts the first line is exactly the source sentence, with neither previous sentence after the marker; the context block states `do not translate them`. `atMostThreePreviousSentencesAreUsed` proves the oldest sentence is excluded when four are supplied.

## Notes

Ask for the translation only, and tell the model the context is not to be translated — otherwise small models translate the context too and you get three sentences back for one.
