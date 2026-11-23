# T056 — Join words split across a line break

| | |
|---|---|
| Phase | P8 — Narration quality |
| Depends on | 016 |
| Unblocks | 057 |
| Status | `blocked` |

**Objective.** A word broken by hyphenation at a line or page boundary ("сво- їм") is spoken as one word: joined at extraction where the line boundary is known, and guarded before synthesis for text already on disk.

## Files

- Modify: `BookReader/Ingestion/PdfImporter.swift` (line and page join)
- Modify: `BookReader/Ingestion/TxtImporter.swift` (`paragraphs(in:)` line join)
- Create: `BookReader/Speech/NarrationTextNormalizer.swift`
- Create: `BookReaderTests/NarrationTextNormalizerTests.swift`

## Steps

1. `PdfImporter.parse` joins the lines of a page with a space. Replace that with a rule: when a line ends in `-`, `‑` (U+2011) or a soft hyphen (U+00AD) **and** the next line starts with a lowercase letter, concatenate with no separator and drop the hyphen; otherwise join with a space. Apply the same rule at the page boundary — a wrapped word can straddle two pages.
2. Apply the same rule in `TxtImporter.paragraphs(in:)`, where wrapped lines are folded into one paragraph.
3. Add `NarrationTextNormalizer.joinHyphenated(_:)` as the pre-synthesis guard: inside one sentence, replace `letter + "-" + whitespace + lowercase letter` with the two letters joined. This is what repairs libraries already imported, because their `text.json` is not going to be re-extracted.
4. Keep four exemptions and test each: never touch em/en dashes (`—`, `–`) or a dash after whitespace (dialogue); never touch a hyphen between digits (`2020-2021`); never touch a hyphen before an uppercase letter (`Київ-Могилянська`, `ISO-8859`); never touch a hyphen that is already inside a joined word.
5. Call the guard from `SynthesisQueue.makeTask` (line ~149) **before** `AudioCache.key` is computed, so the cache key describes what is actually spoken.

## Verification

- [x] Unit table of at least 12 cases: `сво- їм` → `своїм` · `будь-який` unchanged · `по-українськи` unchanged · `— Привіт` unchanged · `2020-2021` unchanged · `Київ-Могилянська` unchanged · `ISO-8859` unchanged · a soft hyphen inside a word · a line-final hyphen at a page boundary
  `xcodebuild test … -only-testing:BookReaderTests/NarrationTextNormalizerTests -only-testing:BookReaderTests/PdfImporterTests -only-testing:BookReaderTests/TxtImporterTests` → 18 tests passed, including the 15-case normalizer table and `joinsWordSplitAcrossAPageBoundary`. `SynthesisQueueTests.joinsWrappedWordBeforeTheCacheKey` proves the engine receives `Це своїм словом.` and the cache key matches that text. See [`../docs/evidence/056-hyphen.txt`](../docs/evidence/056-hyphen.txt).
- [x] Re-import `debug/books/ФУНДАМЕНТАЛЬНИЙ ТА ТЕХНІЧНИЙ АНАЛІЗИ МІЖНАРОДНИХ РИНКІВ.pdf`, then `grep -c '[[:alpha:]]- ' text.json` in that book's folder is 0
  Re-import through the real importer sources wrote `/tmp/t056-out/text.json`: `sentences=7779 paragraphs=308`; `grep -c '[[:alpha:]]- '` → `0` (exit 1, no match). Full suite: 236 tests / 40 suites passed; `Scripts/design-lint.sh` clean.
- [ ] On device, the paragraph that used to pause mid-word narrates without the micro-pause (name the sentence in the evidence)
  **Blocked: the paired iPhone 14 is locked.** `xcodebuild test … T056DeviceEvidenceTests` → `Unlock the test iPhone to Continue`. Candidate sentence: “Завершивши цю дрібну махінацію, фінансисти вмостилися на своїх стільцях зручніше й почали гомоніти про великий бізнес…” (was `сво-` / `їх` across a line in `48 законів влади.pdf`). A simulator proxy with the same Supertonic 3 model and `uk-M1` voice measured raw 3.014 s with a 0.06 s gap at 2.05 s vs joined 2.843 s with no gap there; WAVs and the window analysis are in [`../docs/evidence/056-hyphen.txt`](../docs/evidence/056-hyphen.txt). Physical listening still needs the unlocked iPhone.

## Notes

The hyphen is a line-wrap artefact, not a letter. A blanket "delete every `- `" corrupts dialogue dashes and genuine compounds — that is why the exemptions exist and are under test. F2 in `docs/02-features.md` is the contract. Non-Cyrillic compounds are untested by design — FI-06 in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md).
