# T046 — Bake off the translation engines with numbers

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 045 |
| Unblocks | — |
| Status | `todo` |

**Objective.** A written decision on which engine is the default, based on measurements rather than vibes.

## Files

- Create: `docs/05-translation-bakeoff.md`
- Create: `BookReaderTests/Fixtures/translation/sample-20-sentences.json`

## Steps

1. Take 20 sentences of real literary English (fixed fixture) and the 20 of Ukrainian for the reverse direction.
2. Run each through Apple, Qwen3-1.7B (prompted), Qwen3-0.6B, and TranslateGemma 4B if installed.
3. Record per engine: latency (cold/warm per sentence), peak memory, and a blind quality note — fluency, term consistency, name preservation, whether the extra prompt was honoured.
4. Write the table and a recommendation into `docs/05-translation-bakeoff.md`.

## Verification

- [ ] The doc contains real measured numbers from a physical device
- [ ] A default engine is named, with the reason
- [ ] At least one case where the extra prompt visibly changed the output is quoted

## Notes

Do this before tuning anything. Without the numbers, Q3 in the analysis stays a preference, and the default will get set by whoever last complained.
