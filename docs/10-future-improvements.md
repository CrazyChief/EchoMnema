# 10 — Future improvements and deferred scope

**Rule.** Anything deliberately not built goes here, dated, with the reason and the trigger that should bring it back. Nothing is deleted from this file — a superseded entry gets a `Superseded` line instead. Roadmap tasks link to the entry number (`FI-nn`) instead of carrying the deferral in their own text, so there is exactly one place to read what is missing and why.

Started **2026-11-23**, from the field-fix pass (roadmap tasks 056–065).

| # | Date | Item | Why it waits | Revisit when |
|---|---|---|---|---|
| FI-01 | 2026-11-23 | **Number reading beyond the first cut** — ordinals (`5-й`, `XXI`), currency, clock times, ranges (`1945–1950`), full gender agreement beyond `один/одна` and `два/дві` | T057 implements cardinals, decimals, scale pluralisation and the 1/2 gender heuristic only; everything else needs a morphology table that would double the task | A book is read aloud whose headings or body carry ordinals, money, times or ranges and it sounds wrong |
| FI-02 | 2026-11-23 | **EPUB and FB2 import fixes** | No failing file. Both formats carry real chapter structure and no running heads, so nothing in F17 applies yet | An EPUB or FB2 file imports with visible structure faults (headers, lost chapters, broken words at line ends) |
| FI-03 | 2026-11-23 | **Print-faithful pagination** — pages laid out exactly as the printed book | T065 paginates the reflowed text, so page breaks depend on type size and screen; matching print requires a fixed type size plus the PDF's own text bounds per page | A reader needs to cite printed page numbers while the type size stays changeable |
| FI-04 | 2026-11-23 | **Scanned / OCR PDFs** | T063's zone rules and T064's outline-first chaptering both assume a text layer; an OCR'd scan has none and would import empty or gibberish | A scanned book is imported and loses text |
| FI-05 | 2026-11-23 | **Custom voice (cloning / fine-tune)** | Deferred by owner on quality grounds; T047's Piper gate failed on Ukrainian output. Details in [`06-voice-finetune.md`](06-voice-finetune.md), tasks T048–T050 stay blocked | A Supertonic 3 cloning or fine-tune path with Ukrainian output worth listening to exists |
| FI-06 | 2026-11-23 | **De-hyphenation for languages other than Ukrainian/Russian** | T056's lowercase-letter rule is script-agnostic but its test table is Cyrillic-first; Latin compounds (`self-\nesteem`) behave the same way and are covered, but German `Silbentrennung` and similar are untested | A non-Cyrillic book narrates with a broken word |
| FI-07 | 2026-11-23 | **PDF chapter detection beyond outline and headings** | T064 accepts outline first, heading heuristic second, nothing third. Books with unnumbered decorative headings will import as one chapter | A repeated need: a PDF whose chapters are not detected and cannot be fixed by extending the heading shapes |
| FI-08 | 2026-11-24 | **Layered `Icon Composer` icon** — dark, tinted and clear variants on top of the flat 1024 PNG | Owner chose a single 1024 PNG master: works from iOS 17 up, zero tooling risk, and iOS 26 tints it automatically | The flat icon looks wrong next to system apps that adapt, or an App Store submission asks for the layered asset |
| FI-09 | 2026-11-24 | **Rescuing the pre-rename library** — books, positions and models from the old pre-rename bundle container | The new bundle ID means a new container; the owner accepted a fresh start. The old app remains installed until the new build is verified, so the data still exists | The old library turns out to be worth keeping: pull `Application Support/{Models,Audio}` and the SwiftData store out of the old container before deleting that app |
| FI-10 | 2026-11-27 | **Native 44.1 kHz audio path** — carry the engine's own rate through cache, graph and file writer instead of resampling to 24 kHz | T071 resamples at the engine boundary so playback, cache headers and highlight code stay unchanged; a per-engine rate touches all three | Someone hears the downsample, or a second 44.1 kHz engine arrives |
| FI-11 | 2026-11-27 | **`full_mr` decoder as a quality tier** — the 2.2 GB `zac.gguf` instead of the 452 MB `keep2` | 4.9× the download for a quality difference nobody has measured; T073 judges the pruned decoder first | T073 lands close and a listener blames the decoder, or storage stops being the constraint |
| FI-12 | 2026-11-27 | **Zero-shot cloning from a raw 60-second reference** — `zac-encoder` + `ssl-teacher`, 5.58 GB | Needs the encoder pair on device; shipped voice packs carry precomputed codes and embeddings, which need neither | A reader wants their own voice and accepts a 5.6 GB download |
| FI-13 | 2026-11-27 | **Paragraph-level generation with span-follow timings** — one generation per paragraph instead of per sentence, word highlighting from the model | Per-sentence generation is what the cache, queue and highlight cursor assume; changing it changes what a "sentence" means to `AudioCache` | Cross-sentence prosody is judged poor in T073, or word-level highlighting is asked for |
| FI-14 | 2026-11-27 | **espeak-ng (GPL-3.0) compiled into the vendored sherpa-onnx framework** — any public binary distribution (TestFlight, App Store, a released IPA) attaches GPL-3.0 obligations to the whole app, and GPL-3.0 is widely held to be incompatible with the App Store's terms | The app has only ever been sideloaded to one iPhone, and that is not distribution, so nothing is owed today. Fixing it properly means replacing the phonemiser or shipping complete corresponding source, and neither is worth doing for a personal install | A build leaves the owner's phone — TestFlight, App Store, a shared IPA, a paid release — or the App Store question becomes real |
| FI-15 | 2026-12-02 | **Translation stalls on Qwen3-0.6B** — the smallest translator can hang mid-book and never recover on its own | Fix not written yet; the engine selector already lets a reader route around it by choosing Apple Translation or Qwen3-1.7B | The translation layer gets a timeout plus a fallback engine, and this entry closes with a commit |
| FI-16 | 2026-12-02 | **Narration stalls while translation is active** — with any translation engine selected, playback can stop mid-sentence and stay stopped | Cause not yet isolated; the only recovery is stopping and restarting the narration, which is a workaround for the reader, not a fix | A stall is caught and recovered without the reader noticing, and the cause is written down here |
| FI-17 | 2026-12-02 | **The caret can lag or disappear when resuming an in-progress position** — the highlight fails to follow the voice when playback starts from a stored position rather than from inside the reader | The resume path reaches audio without re-establishing the caret's anchor; the documented path (Continue listening → Open book → Continue from XX%) does re-establish it, which suggests the defect sits in one entry point rather than in the cursor itself | Every entry into playback restores the caret, and `Continue from XX%` stops being the only safe route |
| FI-18 | 2026-12-02 | **Language coverage is `en` and `uk` only** — for narration and for translation, in both directions | Two voices and two sentence-segmentation rules are wired, tested and measured; Supertonic's other 29 languages have never been heard on this device, and shipping them unheard would be a claim the project cannot back | A third language is verified on hardware and its numbers land in [`07-performance.md`](07-performance.md) |
| FI-20 | 2026-12-03 | **Thirteen tests need commercial books that cannot be published**, so CI skips them | They assert running heads, page layout and chapter detection against real editions; the fixture guard (`TestFixtures.hasBooks`) keeps a clone green but leaves that logic unguarded on every push | A synthetic PDF with known running heads, page numbers and chapter breaks is committed, and the affected tests run in CI against it |

## Entries in detail

### FI-01 — Number reading (owner decision, 2026-11-23)

Owner's words: *"let's cover cardinals, decimals, scale pluralisation, and feminine одна/дві by a suffix heuristic for now. Then will improve."* So T057 ships exactly that, and its known gaps are listed here rather than half-implemented. The suffix heuristic is a heuristic: it reads the word after the numeral and picks feminine for `-а`/`-я` endings unless the word is in the masculine exception list (суддя, Ілля, Микола). A book will eventually contradict it — that is the revisit trigger, not a reason to build a morphology dictionary now.

### FI-03 — Print-faithful pagination (owner decision, 2026-11-23)

Owner chose **page flip** over page-awareness for the reader. T065 delivers a paginated reading mode with its own page breaks: page N of M at the current type size, turning by tap or swipe, narration turning the page itself. That page number is *not* the printed page number, and the UI will never pretend otherwise — the printed source page from T062 stays a secondary label. Matching print exactly is a different problem (fixed metrics, printed bounds) and waits here.

### FI-08 — Layered icon (owner decision, 2026-11-24)

Owner's words: *"1024 px PNG master only — works from iOS 17 up, auto-tints on iOS 26, zero tooling risk."* T069 shipped exactly that on 2026-11-26: the flat Echo-arcs 1024 PNG, no alpha, one universal slot. A hand-built multi-variant icon set is how icon sets rot, so the layered path waits here rather than being improvised.

### FI-09 — The old container (owner decision, 2026-11-24)

The rename changes the bundle ID, so iOS treats EchoMnema as a new app and the old container is no longer read. Nothing is destroyed by the rename itself: the container stays on disk while the old app is installed. This entry exists so that "my old library is gone" has a documented answer — and so nobody deletes the old app before deciding.

### FI-05 — Custom voice

The full reasoning, measurements and the gate that failed live in [`06-voice-finetune.md`](06-voice-finetune.md). This entry exists so the deferral is visible from the roadmap side without reading a report.

### FI-10 — Native 44.1 kHz (2026-11-27)

T071's adapter resamples Zonos output 44.1 → 24 kHz with vDSP because `TTSAudioFormat.sampleRate = 24_000` is baked into the cache header, the graph's format and the WAV writer. Nothing is lost that matters for speech, but the resample is a tax paid by every engine to accommodate the one that was first. A per-engine rate belongs in the cache header as a field, not in a constant.

### FI-11 — `full_mr` decoder (2026-11-27)

`zac-keep2.gguf` is 452 MB and roughly 3× faster to decode than the full multi-resolution decoder; `zac.gguf` is 2.2 GB. T073 decides whether the pruned decoder is good enough before anyone spends 4.9× the download on the alternative.

### FI-12 — Raw-reference cloning (2026-11-27)

The 45 MB `spk-encoder.gguf` turns a 60-second clip into a 192-dimensional speaker embedding. Cloning from arbitrary audio without that step needs `zac-encoder.gguf` plus `ssl-teacher.gguf` — 5.58 GB — which is why the shipped voice packs carry precomputed codes and embeddings instead.

### FI-13 — Paragraph-level generation (2026-11-27)

Zonos can generate ten minutes in one pass and streams its first audio after a single frame, but the app synthesises per sentence because that is what `AudioCache` keys, `SynthesisQueue` scheduling and the highlight cursor are built on. If T073 hears clipped prosody at full stops, the answer is paragraph chunks with timings taken from the model's own span locator — a change to what a "sentence" means, not a flag.

### FI-05 — partly superseded (2026-11-27)

Appended under the rule that nothing is deleted: if F21 ships, zero-shot cloning from a 60-second reference replaces the fine-tune chain entirely — `spk-encoder.gguf` produces a speaker embedding on device with no training run. The entry stays for the record until F21 is verified on hardware; T048–T050 stay blocked either way.

### FI-14 — The GPL-3.0 component (2026-11-27)

`Vendor/SherpaOnnxC.xcframework` exports espeak symbols: espeak-ng's *code* is compiled into the framework, and `Vendor/espeak-ng-data` adds its data on top. espeak-ng is GPL-3.0, and the GPL binds the **distributed binary**, not this source tree — so a repository under MIT and a phone that runs a sideloaded build owe nothing today. It becomes a real constraint the moment a build reaches another person: GPL-3.0 wants complete corresponding source for the combined work, and the App Store's terms are widely held to be incompatible with it. The two ways out are a different phonemiser for TTS, or distribution that ships source and satisfies the licence. Both cost more than the problem costs now, which is why the honest answer is "recorded, not fixed". Listed in [`third-party-notices.md`](third-party-notices.md).

### FI-15 — Qwen3-0.6B translator stalls (2026-12-02)

Observed on device: with Qwen3-0.6B selected as the translator, generation can stop partway through a book and stay stopped. The other two engines are unaffected, which is why this is a small-model problem rather than a pipeline problem — but the pipeline has no watchdog, so a stall is indistinguishable from a slow sentence and nothing recovers it. Two things fix it properly: a per-request deadline on the llama.cpp path, and a fallback to Apple Translation for the sentence that timed out. Until then the workaround is choosing a different engine.

### FI-16 — Narration stalls with translation on (2026-12-02)

Any translation engine, same symptom: playback stops mid-sentence. Recovery is manual (stop and restart), which is exactly the kind of defect that hides in a demo and ruins a long listen. It is recorded here before the cause is known so that the fix has a place to close, and so nobody later reads the pipeline documents and assumes a stall is impossible.

### FI-17 — Caret lost on resume (2026-12-02)

Two ways into playback behave differently: entering the reader from the library and tapping a sentence always carries the caret, while resuming a stored position can leave the highlight behind the voice or absent entirely. The workaround is real and documented in the README — *Continue listening → Open book → Continue from XX%* — and the asymmetry it exposes is the useful clue — one entry point rebuilds the anchor and the other appears not to — though that is inference from the workaround, not a traced cause.

### FI-18 — Two languages, on purpose (2026-12-02)

Narration and translation both run `en` and `uk`. Ukrainian is the reason the project exists and English is the source language of most books it will meet; the languages between them exist inside the model and outside the evidence. Note the code: Ukrainian is `uk` (ISO 639-1) throughout — `FilterState.swift:166`, the metadata editor, the model manifests — so any `ua` written in prose means the same thing and should not be introduced as an identifier.

### FI-20 — Fixture-dependent tests and CI (2026-12-03)

Five test sites read PDFs from `debug/books/`, which is git-ignored and withheld from publication for copyright reasons. Before CI existed this was invisible: the suite was green only on the machine that owned the books. Now that the repository runs its own tests on every push, the gap had to be either closed or declared. It is declared — the layout, running-head and PDF-chaptering suites carry `.enabled(if: TestFixtures.hasBooks)` and report as skipped without the fixtures — and the closing move is written down here: a synthetic PDF, generated and committed, with running heads, page-number-only paragraphs and chapter breaks placed deliberately. Then those assertions run everywhere, including CI, and the fixture guard becomes unnecessary.
