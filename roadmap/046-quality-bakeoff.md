# T046 — Bake off the translation engines with numbers

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 045 |
| Unblocks | — |
| Status | `todo` |

**Objective.** A written decision on which engine is the default and whether a quality tier ships, based on measurements rather than vibes.

## Files

- Create: `docs/05-translation-bakeoff.md`
- Create: `BookReaderTests/Fixtures/translation/sample-20-sentences.json`

## Steps

1. Take 20 sentences of real literary English (fixed fixture) and 20 of Ukrainian for the reverse direction.
2. Run each through Apple, Qwen3-1.7B (prompted), Qwen3-0.6B, and — if installed on an ≥ 8 GB device — the quality tier: Gemma 4 E2B Q4_K_M (**3.27 GB**) and/or TranslateGemma 4B (≈2.5–3 GB).
3. **Verify Gemma 4 E2B's Ukrainian explicitly.** Its card claims 140+ languages but does not name `uk`; test the fixed fixture and record pass/fail. A failing check removes it from `models.json` — a 3.27 GB tier that cannot translate Ukrainian is worse than no tier.
4. For Gemma 4 E2B also record whether thinking mode must be disabled for usable latency, and the memory peak (it is ~3× Qwen3-1.7B).
5. Record per engine: latency (cold/warm per sentence), peak memory, and a blind quality note — fluency, term consistency, name preservation, whether the extra prompt was honoured.
6. Write the table and a recommendation into `docs/05-translation-bakeoff.md`.

## Verification

- [ ] The doc contains real measured numbers from a physical device
- [ ] A default engine is named, with the reason, and each model's `ramClass` in `models.json` is justified by a measured peak
- [ ] Gemma 4 E2B has an explicit uk pass/fail line
- [ ] At least one case where the extra prompt visibly changed the output is quoted

## Notes

Do this before tuning anything. Without the numbers, Q3 in the analysis stays a preference, and the default will get set by whoever last complained.
