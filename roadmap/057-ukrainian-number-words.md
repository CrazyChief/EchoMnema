# T057 — Speak Ukrainian numbers as words

| | |
|---|---|
| Phase | P8 — Narration quality |
| Depends on | 056 |
| Unblocks | — |
| Status | `done` |

**Objective.** Digits in a Ukrainian sentence reach Supertonic 3 and Piper as words, so "61" is spoken as "шістдесят один" instead of being skipped, mangled or read with English phonetics.

## Files

- Create: `BookReader/Speech/NumberSpeller.swift`
- Modify: `BookReader/Speech/SynthesisQueue.swift` (apply before the cache key; carry the book language)
- Create: `BookReaderTests/NumberSpellerTests.swift`

## Steps

1. `NumberSpeller.spell(_ text: String, language: String) -> String`. Only `uk` is implemented now; every other language returns the text unchanged, so the English path cannot regress.
2. Cardinals 0…999 999 999 999 in Ukrainian, with scale agreement driven by the last two digits of each three-digit group: 1 → тисяча/мільйон/мільярд, 2–4 → тисячі/мільйони/мільярди, 5–20 and 0 → тисяч/мільйонів/мільярдів. Teens are never regularised: 11 → одинадцять, not "один на десять".
3. Gender for 1 and 2 only, because that is where Ukrainian forces it: default masculine (один, два); feminine (одна, дві) when the number is immediately followed by a word ending in `-а`/`-я` that is not in a short exception list of masculine nouns with that ending (суддя, Ілля, Микола). Record the limitation in the evidence instead of pretending full agreement.
4. Decimals written with `,` or `.` are read as "кома" plus the fractional digits individually: `3,14` → "три кома один чотири".
5. Spell standalone numeric tokens only — a number bounded by non-alphanumeric characters. Leave `COVID-19`, version strings, and anything inside a URL or an e-mail address untouched.
6. Do not touch ordinals (`5-й`, `XXI`), currency, clock times or ranges. List them as known gaps in the task evidence rather than half-implementing them.
7. Pass `book.sourceLanguage` into `SynthesisQueue.load`/`append` and run the normaliser inside `makeTask` before `AudioCache.key`, so the key matches the spoken text. Old audio-cache entries stop matching and age out through the LRU.

## Verification

- [x] The four cases from the field report: 61 → шістдесят один · 2 → два · 163 → сто шістдесят три · 4389 → чотири тисячі триста вісімдесят девʼять
  All four are in the `NumberSpellerTests` table; `xcodebuild test … -only-testing:BookReaderTests/NumberSpellerTests` → 3 tests passed.
- [x] Boundary table of at least 25 cases green: 0, 1, 2, 5, 11, 21, 100, 101, 1000, 1001, 2000, 5000, 21 000, 1 000 000, 2 000 000, `007`, `3,14`, `1945 році`, `2 книги` → дві книги
  41-case table green, including every listed boundary and `2 книги → дві книги`. Output in [`../docs/evidence/057-number.txt`](../docs/evidence/057-number.txt).
- [x] On device with Supertonic 3 and the `uk` voice, a sentence containing `61` and one containing `4389` are narrated as words (record both)
  Physical iPhone 14, iOS 27.2.1, Supertonic 3 `uk-M1`: `У 61 році сталося диво.` → 3.107 s and `На складі лежало 4389 книг.` → 5.351 s. Both WAVs are in [`../docs/evidence/057-number-audio/`](../docs/evidence/057-number-audio/); engine input and test output are in [`../docs/evidence/057-number.txt`](../docs/evidence/057-number.txt).
- [x] An English book, and a Ukrainian sentence containing `COVID-19`, pass through unchanged
  `leavesOtherLanguagesUntouched` and the `COVID-19` table row pass (`en` and `und` return the input; `COVID-19 → COVID-19`).
- [x] Playing the same sentence twice is served from the audio cache — no second engine call
  `queueSpellsBeforeTheCacheKeyAndReplaysFromCache`: engine receives the spelled sentence once, the cache file is keyed by that text, and replay leaves `recorded.count == 1`.

## Notes

This is a language feature, not a formatting trick: the numbers must be spelled the way a Ukrainian narrator says them, and the scale nouns need plural agreement or the output sounds foreign. The test table is the specification. Ordinals, currency, clock times, ranges and gender beyond 1/2 are deferred on purpose — FI-01 in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md) carries that decision and its revisit trigger.
