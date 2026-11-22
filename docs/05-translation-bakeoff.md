# 05 — Translation bake-off (T046)

**Decision in one line:** Apple stays the default engine, Qwen3-1.7B is the
promptable model on every 6 GB iPhone (after a one-line parser fix this task
had to make to measure it at all), Qwen3-0.6B is demoted to a uk→en-only
fallback, and **no quality tier ships** in this release.

Every number below was measured on the development iPhone against the fixed
corpus in [`BookReaderTests/Fixtures/translation/sample-20-sentences.json`](../BookReaderTests/Fixtures/translation/sample-20-sentences.json)
(20 literary English + 20 literary Ukrainian sentences, proper names included).
Raw output: [`docs/evidence/046-quality-bakeoff.txt`](evidence/046-quality-bakeoff.txt).

| | |
|---|---|
| Device | the test iPhone — iPhone 14 (`iPhone14,7`), iOS 27.2.1 (24B156) |
| Measured RAM class | `physical_memory = 5 986 615 296` B → `ramClass 6` |
| Run | `xcodebuild test-without-building -scheme BookReader -destination 'id=3BA5A80F-…' -only-testing:BookReaderTests/TranslationBakeoffDeviceTests` |
| Harness | [`BookReaderTests/TranslationBakeoffTests.swift`](../BookReaderTests/TranslationBakeoffTests.swift) |
| Corpus | 20 EN → uk, 20 UK → en, one `translate` call per sentence, `temperature 0.2` |
| Run time | 207 s for 120 translations, whole suite |

Definitions:

- **cold** — first sentence after the model load (prompt evaluation included).
- **warm** — mean of sentences 2…20 of the same direction.
- **peak RSS** — `resident_size` minus the pre-load `resident_size`. This counts
  mmap'd GGUF pages; `phys_footprint` alone reported only 400 MB for a 1 GB
  model, and `os_proc_available_memory()` under-reported the same way.
- **Apple** translates a batch, so its per-sentence figure is amortised over 20.

## 1. Measured numbers

| Engine | Model bytes | Load | uk → en cold / warm | en → uk cold / warm | Peak RSS | Empty answers | Book-title answers | Blind wins (20 samples) |
|---|---|---|---|---|---|---|---|---|
| Apple Translation | system, out of process | n/a | 0.06 s (batch 1.29 s) | 0.04 s (batch 0.71 s) | not in this process | 0 / 40 | 0 / 40 | **18 / 20** |
| Qwen3-1.7B IQ4_XS | 1 010 383 424 | 1.79 s | 1.88 s / 2.08 s | 11.62 s / 4.62 s | **1 286 MB** (dirty 400 MB) | 0 / 40 | 1 / 40 | 2 / 20 |
| Qwen3-0.6B Q4_K_M | 396 705 472 | 0.95 s | 0.85 s / 1.04 s | 0.87 s / 0.90 s | **647 MB** (dirty 345 MB) | **7 / 40** | **12 / 40** | 0 / 20 |
| Gemma 4 E2B Q4_K_M | 3 427 880 384 | not run on iPhone | — | — | 3.27 GiB file, 3 679 MB max RSS on host | — | — | — |

Both GGUF engines unload cleanly on the device: available memory returns to
within 335 MB (1.7B) and 18 MB (0.6B) of its pre-load value, so switching
between them does not leak.

## 2. Quality — blind sample

Twenty sentence sets (ten per direction) were shown with each engine relabelled
to a per-sentence shuffled `A/B/C`, then scored for fluency, term consistency and
name preservation before the key was read.

**Apple 18, Qwen3-1.7B 2, Qwen3-0.6B 0.** Qwen3-1.7B's two wins were both
uk → en, where it reads well; in en → uk it loses names and long clauses.

Quoted verbatim from the run:

- **Qwen3-0.6B, en → uk — broken.** 12 of 20 answers are the book title from the
  prompt and 7 more are empty, leaving **1 usable translation out of 20**:
  `T046Q qwen0.6b en-uk 01 Тіні забутих предків`.
- **Qwen3-1.7B, en → uk — usable but rough.** `Mr Darcy` → `Даркі`, and the same
  defect as above leaks once:
  `Тінь забутих предків. Розділ 1. Зима прийшла рано, і з ним тиша, яку не встигли відчути жодна, ніхто.`
- **Qwen3-1.7B, uk → en — good.** Both of its blind wins are in this direction,
  e.g. `Kyiv that morning was gray, and the Dnieper slowly carried its waters
  beneath the low sky.` Regional terms are still a coin flip: it turned
  `трембіта` into `tambourine`, while Apple kept `trembita` but garbled the verb
  after it (`trembita eming`).
- **Qwen3-0.6B, uk → en — fast, wrong meaning:** `Ліс мовчить` → `The forest speaks`.

## 3. The defect this bake-off found, and the one-line fix

The first run gave Qwen3-1.7B **0 / 20 usable uk → en answers**: every call
returned the seven characters ` thinking`. The raw stream, reproduced with the
same hand-built prompt on `llama.cpp` `b11669`:

```
<|im_start|>assistant
 thinking
The forest is silent, and only the wind whips the tops of the old trees.
```

The model translates correctly. `LlamaTranslationEngine.parse` only stripped a
*closed* think block (`…</think>`), so a bare opening tag became the answer and
the app would read the word “thinking” aloud.

Fix (this branch): skip a ` thinking` / `Thinking` line while looking for the
first answer; regression test `bareThinkTagIsNotTheAnswer` in
[`LlamaRunnerTests.swift`](../BookReaderTests/LlamaRunnerTests.swift) (it failed
before the change, passes after). The numbers above are the post-fix run; the
pre-fix run is kept as
[`docs/evidence/046-raw-before-parse-fix.log`](evidence/046-raw-before-parse-fix.log).

The prompt still asks for `/no_think` and Qwen3 still opens a think block, so
the tag will come back whenever the model feels like reasoning. Stripping it in
`parse` is the durable guard; a token-level `enable_thinking = false` would make
the model skip it in the first place and is the follow-up worth having.

## 4. Gemma 4 E2B — explicit Ukrainian verdict

> **uk: PASS.** 20 / 20 Ukrainian sentences of the fixed corpus produced
> complete, fluent English. `Ліс мовчить, і тільки вітер гойдає верхівки старих
> смерек.` → `The forest is silent, and only the wind sways the tops of the old
> firs.` Names survive (`Іван` → `Ivan`, `Київ` → `Kyiv`, `Дніпро` → `Dnieper`,
> `Ланюк` → `Lanyuk`), with one mixed-script slip (`Марічка` → `Mariчка`).

Measured on the host, because **no ≥ 8 GB iPhone was available**: `Anna`
(`iPhone16,2`, 8 GB) is listed by `devicectl` as `unavailable`, and the connected
iPhone 14 is a 6 GB device on which a 3.27 GB model is not offered at all
(`ramClass 8`). So this is a model check of the same bytes
(`SHA-256 71e6e8cb…51a90c94`, identical to `models.json`) with `llama.cpp`
`b11669`, not an iPhone latency measurement.

**Thinking mode must be off.** With `--reasoning auto` the same sentence spends
its budget on a preamble and never reaches the translation:

```
MODE=auto wall=3.6s
OUT: Thinking Process: 1. **Analyze the Ukrainian sentence:** "Не питай мене,
що я зробив…" * "Не питай мене" - Imperative, negative command. 2. **Determine
the tone and meaning:** The sentence is a strong, …
MODE=off wall=1.5s
OUT: Don't ask me what I did, because I won't tell you anyway.
```

Memory: `maximum resident set size 3 679 010 816` B (3.43 GB) on the host, and the
weights alone are 3.27 GiB. The iPhone 14 reported `avail_now_mb=2744` with the
app idle — less than the file, before any KV cache:

```
T046 gemma uk=NOT_RUN model_ram_class=8 device_ram_class=6
     file_bytes=3427880384 avail_now_mb=2744
```

That is the measured justification for `ramClass: 8`, and the reason the tier is
not merely “discouraged” on 6 GB: it cannot be mapped.

## 5. Did the extra prompt change anything?

Yes, and the glossary channel is the one thing Apple cannot do. Same model, same
source, `qwen1.7b` uk → en, plain versus `glossary: тиша=stillness` plus *“Translate
тиша as stillness, never as silence.”*

```
source:   Зима прийшла рано того року, і разом із нею прийшла тиша, яку ніхто не знав, як розбити.
plain:    Winter came early that year, and with it came the silence that no one knew how to break.
prompted: Winter came early that year, and with it came stillness, which no one knew how to break.
```

The same prompt also repairs grammar in en → uk:

```
source:   Mr Darcy said nothing, but his silence was louder than any answer.
plain:    Даркі зробив нічого, а його тише, ніж будь-яка відповідь.
prompted: Даркі зробив нічого, але його тиша була більшою, ніж будь-яка відповідь.
```

Vocabulary and syntax follow the prompt; the name does not (`Даркі` in both).

Apple has no such channel: `AppleTranslationEngine.maxContextSentences` is `0`,
so it cannot honour a glossary or an extra instruction at all. That is the only
reason a GGUF tier is needed, and the reason the default cannot simply be
“Apple everywhere”.

## 6. `ramClass` in `models.json`, justified by a measured peak

| Model | `ramClass` | Measured peak | Why |
|---|---|---|---|
| `qwen3-1.7b-iq4xs` | 6 | 1 286 MB resident (400 MB dirty) | Ran end-to-end on the 6 GB iPhone 14 with 2 878 MB free at load. A 4 GB phone leaves roughly 1.8–2.0 GB, which this peak plus a TTS engine and audio buffers would exceed. |
| `qwen3-0.6b` | 6 | 647 MB resident (345 MB dirty) | Fits 6 GB with large headroom; 6 is the smallest class in the manifest and no 4 GB device was measured, so do not promote it to 4 on this evidence. |
| `gemma-4-e2b-q4km` | 8 | 3.27 GiB file, 3 679 MB host RSS, 2 744 MB free on the 6 GB phone | Cannot be mapped on 6 GB; only an 8 GB device can hold it beside the app. |

No `models.json` value changed: the measurement confirms all three.

## 7. Recommendation

1. **Default engine: Apple Translation.** 18 of 20 blind wins, 0.04–0.06 s per
   sentence, 30–115× the throughput, no in-process memory. This matches the code (`ReaderView` stores
   `translationEngine = "apple"` by default) and is now backed by numbers rather
   than preference.
2. **Promptable model: Qwen3-1.7B on 6 GB and up.** Only on-device model that
   completed both directions (0 empty, 1 book-title slip in 40), 2.08 s/sentence
   uk → en and 4.62 s/sentence en → uk at a 1.29 GB peak.
   `LlamaTranslationEngine.recommendedModelID` now requires `ramClass >= 6`
   (was `>= 8`), so the measured 6 GB phone gets 1.7B instead of 0.6B; the Piper
   and Supertonic rules are unchanged, and the policy test
   `onePointSevenBillionTierNeedsSixGigabytesAndPiper` pins it.
3. **Qwen3-0.6B: uk → en only.** 1.04 s/sentence and acceptable quality there;
   unusable for en → uk (12 book-title answers, 7 empty) until the prompt makes
   it stop echoing `Book:`. Keep it as the low-memory fallback, never the default.
4. **Quality tier: does not ship in this release.** Gemma 4 E2B passes the
   Ukrainian check and stays in `models.json` at `ramClass: 8` (a failing check
   deletes it; this one passed), but 3.27 GB cannot fit any 6 GB iPhone and its
   on-device latency was not measurable on the hardware available. It would add
   a 3.27 GB download to buy prompt support that Qwen3-1.7B already provides at
   1.29 GB peak. It was never compared with Apple or Qwen on this device, so its
   quality is unranked against them. Revisit only after a measured 8 GB run shows
   a gap worth 2 GB of storage.

## 8. Not measured

- Gemma 4 E2B / TranslateGemma 4B **on-device** latency and peak — no 8 GB
  iPhone was available (`Anna: unavailable`). The uk verdict is a host model
  check, not an iPhone number.
- TranslateGemma 4B was not downloaded: it is also a `ramClass 8` tier and the
  one tier question the task asked was already answered by Gemma.
- Apple memory: the framework runs out of process; the app's own footprint does
  not change during a translation.
