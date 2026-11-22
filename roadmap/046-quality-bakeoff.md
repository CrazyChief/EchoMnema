# T046 — Bake off the translation engines with numbers

| | |
|---|---|
| Phase | P5 — Translation |
| Depends on | 045 |
| Unblocks | — |
| Status | `done` |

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

- [x] The doc contains real measured numbers from a physical device
  iPhone 14 (`iPhone14,7`), iOS 27.2.1, `physical_memory=5986615296`
  (`ramClass 6`): Apple 0.04–0.06 s/sentence, Qwen3-1.7B 2.08 s/sentence
  uk→en and 4.62 s en→uk at a 1286 MB peak, Qwen3-0.6B 1.04 s/0.90 s at 647 MB.
  All 120 translations and the run header are in
  [`docs/evidence/046-quality-bakeoff.txt`](../docs/evidence/046-quality-bakeoff.txt).
- [x] A default engine is named, with the reason, and each model's `ramClass` in `models.json` is justified by a measured peak
  Default: Apple Translation — 18 of 20 blind wins and 30–115× the speed.
  `qwen3-1.7b` = 6 (1286 MB measured, 2878 MB free at load on the 6 GB phone);
  `qwen3-0.6b` = 6 (647 MB, smallest manifest class, no 4 GB device measured);
  `gemma-4-e2b` = 8 (3.27 GiB file, 2744 MB free on the 6 GB phone).
  Doc §6.
- [x] Gemma 4 E2B has an explicit uk pass/fail line
  **PASS** — 20/20 Ukrainian sentences translated fluently on the host
  (`llama.cpp b11669`, SHA-256 matches `models.json`); no 8 GB iPhone was
  available (`Anna: unavailable`). Thinking mode must be off. Doc §4.
- [x] At least one case where the extra prompt visibly changed the output is quoted
  `the silence that no one knew how to break.` → `stillness, which no one knew
  how to break.` (glossary `тиша=stillness`), plus a grammar repair in en→uk.
  Doc §5.

Output in [`docs/evidence/046-quality-bakeoff.txt`](../docs/evidence/046-quality-bakeoff.txt):
device run 207 s, 1 test passed, 120 translations; 4/4 `LlamaRunnerTests`.

The bake-off also found a defect in `LlamaTranslationEngine.parse`: a bare
` thinking` line became the answer, so Qwen3-1.7B returned 0/20 usable uk→en
sentences before the fix. One skipped-line rule plus
`bareThinkTagIsNotTheAnswer` in `LlamaRunnerTests` fixes it; pre-fix log kept as
[`docs/evidence/046-raw-before-parse-fix.log`](../docs/evidence/046-raw-before-parse-fix.log).

## Notes

Do this before tuning anything. Without the numbers, Q3 in the analysis stays a preference, and the default will get set by whoever last complained.

The decision also changed the code: `LlamaTranslationEngine.recommendedModelID`
now requires `ramClass >= 6` (was `>= 8`), so the measured 6 GB phone gets
Qwen3-1.7B instead of the 0.6B that answered 1 of 20 en→uk sentences. Pinned by
`onePointSevenBillionTierNeedsSixGigabytesAndPiper`.
