# 02 — Feature specification

Every feature below is independently shippable and decomposed into atomic tasks in `roadmap/`. Format: **What / Rules / Acceptance / Edge cases / Tasks**.

---

## F1 — Import (file ingestion)

**What.** User picks files via `UIDocumentPickerViewController` (any of `.epub .txt .pdf .fb2`), the app copies them into its own storage, parses, and adds a book.

**Rules.**
- Copy first, parse second: the source file is duplicated into `Application Support/Books/<id>/source.<ext>` before any parsing (the picker URL is security-scoped and ephemeral).
- Duplicate detection: same `fileSize + sha256(prefix 64 KB)` → offer "already in library, open it?" instead of importing twice.
- Import is asynchronous with visible per-file progress; the library stays usable.
- Batch import (multiple files) is supported; failures are reported per file, never as one generic error.

**Acceptance.**
- Each of the four formats imports a real book and appears in the gallery with title + cover or placeholder.
- A corrupt/truncated file produces a specific error message and leaves no half-imported row in the library.
- Importing the same file twice does not create a second book.

**Edge cases.** DRM-protected EPUB (fail cleanly: "DRM-protected, not supported"); 0-byte file; a .pdf with zero extractable text (see F2); filenames with Unicode/emoji; 200 MB PDF.

**Tasks.** T009 · T010 · T011 · T012 · T013 · T014 · T016

---

## F2 — Text extraction & normalisation

**What.** Convert a source document into a normalised, ordered structure: `chapters → paragraphs → sentences`, with stable sentence IDs.

**Rules.**
- Output is one JSON per book (`text.json`): `[{chapter, title, paragraphs:[[sentence]]}]`.
- Encoding detection chain: BOM → valid UTF-8 → CP1251 → CP866 → UTF-16LE/BE. Manual override exposed in the metadata editor.
- HTML entities and inline markup stripped; `<br>`/block tags become paragraph breaks; `<ruby>`/footnote links flattened to text.
- Sentence segmentation is language-aware for **English and Ukrainian**, protecting: initials (`J. R. R. Tolkien`), titles (`Mr.`, `Dr.`, `проф.`), numeric decimals (`3.14`), ordinals (`1890-ті`, `2-й`), abbreviations (`e.g.`, `т.д.`), quotes `«…»` `“…”`, ellipses `…`/`...`, and dialogue dashes `—`.
- Sentences keep their original index so the cursor can round-trip to exact text.
- PDF: extraction via `PDFPage.string`; if >80 % of pages yield <20 characters, mark the book `needsOCR` and refuse rather than produce an empty shell.
- EPUB: OPF `manifest`/`spine` order respected (not file-name order); `nav`/`ncx`/`toc.ncx` used for chapter titles; cover taken from OPF `cover-image` or first `properties="cover-image"` item.
- FB2: `<body>`→`<section>`→`<p>`; `<binary>` images decoded only for the cover; `<epigraph>`, `<poem>`, `<cite>` preserved as separate paragraphs.

**Acceptance.**
- For each of 8 fixture books (2 per format; 1 EN + 1 UK each) the extractor produces the expected chapter count, no `�` characters, and sentences that end on real sentence boundaries.
- CP1251 `.txt` and CP1251 `.fb2` both extract clean Cyrillic.
- `text.json` for a 300-page book is produced in < 8 s on an iPhone 13-class device.

**Edge cases.** Nested EPUB spine items; EPUB with no NCX; FB2 with inline `<binary>` of 3 MB; PDF with two-column layout (acceptable degradation: paragraph order may interleave — documented, not fixed); books with a single 100 k-word chapter (must not hang: chunked parsing).

**Tasks.** T009 · T010 · T011 · T012 · T013 · T014 · T015

---

## F3 — Library gallery

**What.** The home screen: a grid of covers with title/author, progress ring for started books, and an entry point to Now Playing.

**Rules.**
- 2-column adaptive grid (3 on iPad), cover aspect 2:3, `FLXCard` chrome, no borders.
- Cover: extracted image if present; otherwise a generated placeholder = deterministic gradient from `hash(title)` in the emerald→charcoal family + initials + title.
- Each cell shows: cover, title (2 lines max), author (1 line), progress ring when `progress != nil`, badge "Done" when `finished`.
- Sorted by `lastOpenedAt` desc by default (F7 owns sorting).
- Long-press → context menu: Open, Edit metadata, Move to category, Delete.

**Acceptance.**
- 60 books scroll at 60 fps on device; no image decode on the main thread (thumbnails pre-rendered and cached).
- Progress ring reflects the persisted position after a cold launch.
- Deleting a book removes its source file, text, audio cache and translation cache.

**Tasks.** T017 · T023 · T024

---

## F4 — Book detail

**What.** A screen between library and reader: cover, metadata, chapter list, per-book settings, "Play" CTA.

**Rules.**
- Primary CTA: `FLXButton("Listen", variant: .primary)` — emerald, black text, emerald glow (design spec §4).
- Secondary: `FLXButton("Continue from 12%" / "Start over", variant: .secondary)` — milk, black text.
- Shows: total listening time estimate (words ÷ ~150 wpm), chapters with per-chapter completion dot, current translation/voice config as `FLXBadge`s.
- Chapter tap → reader at that chapter.

**Acceptance.** Detail screen renders from persisted data only (no parsing); every chapter opens at sentence 0 or its saved position, depending on resume mode.

**Tasks.** T018 · T023 · T026

---

## F5 — Categories

**What.** One primary category per book (Bookshelf-like), user-managed.

**Rules.** Category = name + order + colour badge. Create/rename/reorder/delete. Deleting a category does **not** delete books (books fall back to "Unsorted"). Assignment via detail screen or bulk action from a filtered list.

**Acceptance.** Category assignment persists; the category chip in the filter bar and the book's badge agree; deleting a category with 20 books keeps all 20.

**Tasks.** T019

---

## F6 — Tags

**What.** Many-to-many free-form tags with optional colour.

**Rules.** Autocomplete from existing tags while typing; normalise case ("Sci-Fi" == "sci-fi"); a tag chip is removable in place; creating a tag inline while editing a book is supported.

**Acceptance.** A book can carry N tags; filtering by any single tag returns it; renaming a tag updates every book.

**Tasks.** T020

---

## F7 — Filter, search, sort

**What.** One filter bar that composes category × tag(s) × query × completion state.

**Rules.**
- Composition is AND across facets, OR within a facet (multi-tag).
- Search covers title, author, tag, category. Case- and diacritic-insensitive (`String.folding(options: [.caseInsensitive, .diacriticInsensitive])`).
- Active filters render as removable chips; a "Clear" action appears only when something is active.
- Empty result state is `FLXEmpty`, not a blank grid.
- Sort: Recent, Title, Author, Date imported, Longest.

**Acceptance.** Query `category=Tech AND tag∈{ai, ios} AND q="swift"` returns exactly the expected fixture books; filter state survives navigation into a book and back.

**Tasks.** T021 · T022 · T023

---

## F8 — Model manager

**What.** Download, verify, activate and delete the on-device models (TTS + LLM). This is R5.

**Rules.**
- `Resources/models.json` manifest entry: `id, kind, displayName, version, url, bytes, sha256, ramClass (2/4/6/8 GB), license, licenseURL, files[]`.
- Download via `URLSession` background-capable configuration, resumable, progress per model, cancel supported.
- SHA-256 verified after download; mismatch → delete + explicit error.
- Install layout: `Application Support/Models/<id>/<version>/…`; activation writes `InstalledModel`.
- Only models matching the device's RAM class are offered by default ("Show all" toggle).
- License text shown before download (OpenRAIL-M for Supertonic and Piper-compatible voices, Gemma terms for Gemma 4 E2B / TranslateGemma, Apache-2.0 for Qwen3).
- Model rows show: size, installed state, RAM class, "Active" selector, Delete.
- Deleting the active model warns and requires choosing a replacement.

**Acceptance.** Airplane-mode download fails with a retryable error, not a crash. A tampered file (flipped byte) is rejected by checksum. After deleting the TTS model, pressing Play triggers the "download model" flow instead of silence.

**Tasks.** T032 · T051 · T052

---

## F9 — TTS engine & voices

**What.** Text→audio on device, for English and Ukrainian, via the `TTSEngine` protocol.

**Rules.**
- Primary engine: **Supertonic 3** (ONNX, 31 languages incl. `uk`), voices = its preset voice styles.
- Fallback engine: **Piper** `uk_UA-ukrainian_tts-medium` (3 speakers) + an English VITS voice, through sherpa-onnx.
- Voice list is filtered by the book's language; a voice whose language ≠ book language is flagged with a warning badge ("voice is Ukrainian, text is English").
- Rate control 0.5–2.0× (engine `lengthScale`), pitch untouched.
- Synthesis is per sentence; results cached by `sha256(text + voiceID + engineID + rate)`.
- Engine failure (missing model, ONNX error) degrades to the fallback engine and surfaces a `FLXToast`, never a silent stop.

**Acceptance.**
- An English sentence and a Ukrainian sentence both synthesise on device with the primary engine, with intelligible output (manual listening check, T053).
- Same sentence played twice returns the cached buffer (assert via log, no re-synthesis).
- Switching voice re-synthesises from the current sentence onward, not from the chapter start.

**Edge cases.** Sentence > 400 chars (split into TTS-safe sub-chunks with punctuation-aware split, cursor still advances one sentence); numbers, dates, Latin brand names inside Ukrainian text; emoji (stripped before TTS); empty/whitespace "sentences" (skipped, never queued).

**Tasks.** T031 · T033 · T034 · T037 · T038

---

## F10 — Playback control (live / pause / resume)

**What.** Gapless audio playback with play, pause, resume, next/prev sentence, next/prev chapter, seek within the current sentence.

**Rules.**
- Pause keeps the audio graph and buffers alive; resume continues within < 200 ms.
- Now Playing + lock screen + AirPods controls drive the same coordinator (no duplicate state).
- Sentence-skip is the transport unit; chapter-skip via long-press or list.
- Playback continues with screen locked / app backgrounded (background audio mode).
- Interruptions (call, Siri) pause and resume per system policy; unplugging headphones pauses.
- Speed changes apply from the next sentence boundary (never mid-buffer) to avoid pitch artefacts.

**Acceptance.**
- Lock screen shows title/author/cover and its play/pause act on the app.
- 10 minutes of playback in the background with zero gaps or stalls (device test).
- Pause → force-quit → relaunch → "Resume" returns to the same sentence (F13).

**Tasks.** T035 · T036 · T037

---

## F11 — Translation engine + context prompt

**What.** Translate text on device, with an optional extra prompt to make translation context-aware.

**Rules.**
- Engines behind `TranslationEngine`: Apple (fast, plain, no prompt), Qwen3-1.7B / 0.6B (promptable, default for context-aware use), and one **quality tier** — Gemma 4 E2B (Q4_K_M, **3.27 GB**) or TranslateGemma 4B (≈2.5–3 GB), whichever wins T046, offered only on ≥ 8 GB devices (`00-analysis.md` §2.3b).
- `TranslationContext` passed to promptable engines: target language, previous 2–3 source sentences, chapter title, book title/author, a user glossary (`term=переклад` lines), and the free-text `extraPrompt` (per book, persisted).
- Prompt is assembled in `TranslationPrompt.swift` — one place, testable, never inline strings scattered in views.
- Apple engine ignores `extraPrompt`; UI must say so instead of silently discarding it ("This engine does not support extra instructions").
- Target language list = intersection of the translation engine's languages and the active TTS model's languages (RK7).
- Translated text is cached per `sha256(text + engineID + promptHash + targetLang)`; changing the prompt invalidates the cache for that book (with a warning + "re-translate from here").

**Acceptance.**
- Given `extraPrompt = "Це художня література. Зберігай імена персонажів без змін."`, the Qwen3 engine produces a translation that keeps character names in Latin script (manual check on a fixed 20-sentence sample).
- Switching target language re-translates from the cursor; already-cached sentences of the old language are not served.
- With Apple engine active and `extraPrompt` set, the UI shows the "not supported" notice.

**Tasks.** T039 · T040 · T041 · T043 · T045

---

## F12 — Translate-and-read pipeline (auto-continue + moving cursor)

**What.** The mode where the app translates ahead and speaks the translation while the cursor advances — R4 + R13.

**Rules.**
- Lookahead worker keeps ≥ 12 translated sentences ahead of the cursor (≥ 60 s of audio).
- If the translator falls below 2 available sentences, playback pauses and shows "translating…" rather than switching language mid-sentence.
- Highlight follows the spoken text: in translated mode, the *translated* sentence is highlighted; the original is one tap away (F16).
- Translation and TTS for the same sentence are sequenced (translate → synthesize) but pipelined across sentences (sentence N synthesises while N+1 translates).
- Seeking invalidates the in-flight window and restarts the lookahead from the new cursor.
- Cancellation: any seek/pause/stop cancels in-flight translation and TTS tasks (Task-based, cooperative).

**Acceptance.**
- Play a 10-minute translated session with no audible stall after the first 30 s.
- Jump to chapter 5 → first audio arrives in < 6 s (translation + synthesis of one sentence cold).
- Pause for 10 minutes → resume does not replay already-spoken sentences.

**Tasks.** T034 · T042 · T044 · T045

---

## F13 — Progress, resume, position persistence

**What.** Exact resume across launches, plus "continue listening" surfaces.

**Rules.**
- Persist `(chapter, sentence, audioOffset)` after every sentence boundary and on pause/background.
- On launch, the library offers "Continue: <book> — ch. 3, 24%".
- Resume prompt when opening a book with progress: "Continue from 24%" (primary) vs "Start over" (secondary).
- Progress ring = sentencesSpoken / totalSentences.
- Finishing the last sentence marks `finished` and shows the `FLXEmpty`-style completion state in the player.

**Acceptance.** Kill the app mid-sentence, relaunch, resume → same sentence, offset within ±0.5 s. Progress survives audio-cache purge.

**Tasks.** T028 · T035

---

## F14 — Custom voice (record → train → import) — DEFERRED 2026-11-23

**Status: not shipped.** The owner rejected Piper's Ukrainian narration quality
(T047 7/10; T048 owner probe ~0.32 WER). T048–T050 are blocked pending a new
Supertonic 3 cloning/fine-tune feasibility gate. Preset voices only. The text
below records the old Piper design; do not implement it.

**What.** Turn the owner's own voice into a narrating voice: the app records a training corpus, exports it, and imports the resulting fine-tuned VITS ONNX. R2/R6 are satisfied by a **two-machine workflow**, because zero-shot on-device cloning is not deliverable on an iPhone — measured in `00-analysis.md` §2.2b: ZONOS3-Mini needs 2.7–6.6 GB of runtime assets (codec alone is 2.1 GB, the cloning encoder 3.8 GB) alongside the translator, which does not fit. Rejected by the owner, on measurement.

**Rules.**
- **Corpus capture:** guided fixed passages; **20–30 min minimum, 45–60 min recommended** across several sessions; mono 24 kHz WAV, peak −3 dBFS, silence-trimmed; saved under `Voices/<id>/corpus/` with a `metadata.csv` in Piper's `wav|text` format. Progress is visible and resumable — this is a chore that spans days.
- **Export:** one tap → ZIP (wavs + `metadata.csv`) shared through Files/AirDrop. The app has **no network upload path at all**.
- **Import:** `.onnx` + `tokens.txt` (+ optional `config.json`) via the document picker → validated (must load and synthesise one probe sentence) → appears as a `CustomVoice` under "My voices".
- **Engine:** `CustomVoiceEngine` uses the *same* sherpa-onnx VITS path as Piper, pointed at the imported model. No new runtime, no new memory class — a `medium` fine-tune is 60–80 MB. Inference only.
- **Training is off-device** (Piper VITS fine-tune from a `uk_UA` checkpoint per `piper1-gpl/docs/TRAINING.md`). The app never trains and never claims to; the Voice studio says the phone only runs inference.
- Voice picker groups "Preset" and "My voices"; a custom voice is selectable per book and falls back to the preset voice with a toast if its file is missing.
- Legal/ethical: personal use, owner's own voice only. A notice on the capture screen says so. No sharing of voices.

**Acceptance.**
- Recording 5 minutes of corpus, force-quitting, relaunching → capture resumes and counts recorded minutes accurately.
- Export produces a ZIP whose `metadata.csv` line count equals the recorded passage count, with UTF-8 Ukrainian text intact.
- A fine-tuned ONNX trained on the Mac imports, validates and appears in the picker; switching back to a preset voice works without restarting playback. Full custom narration ships only after the training-quality gate is cleared (see T047 result below).
- A corrupt or foreign ONNX fails validation with a specific message and never appears in the picker.
- With no custom voice installed, the Voice studio explains the three steps — never a disabled mystery button.

**T047 gate result (2026-11-23).** The desktop→device path passes: a 77 MB
`medium` fine-tune loads in 0.78 s, uses 158.7 MB and runs at device RTF 0.059 with
recognisably matching timbre. The **training-quality** half misses: a 25-minute
corpus produces 7/10 intelligible novel sentences even at 2,000 epochs, and the
failures persist from 1,000 epochs. F14 therefore ships corpus capture + import
+ preset narration now; custom narration is deferred to the macOS trainer with a
45–60 minute corpus. Details: `06-voice-finetune.md`.

**Edge cases.** Only 3 minutes recorded (warn that ≥15 min is recommended, allow export); noisy-room corpus (the app cannot judge quality — say so plainly instead of pretending); `tokens.txt` mismatch with a different base voice; custom voice deleted while a book references it; corpus recorded across two languages (blocked — one voice, one language).

**Tasks.** T047 (desktop gate) · T048 · T049 · T050

---

## F15 — Design system & theming

**What.** A single charcoal/emerald theme applied through FlexNative `swiftui-flx` tokens, satisfying R15 + R16.

Full detail in `03-design-spec.md`. Acceptance summary: no hardcoded colours/spacings/fonts in feature code (grep gate), no visible borders anywhere, emerald glow only on primary CTAs and the playing state, `AccentColor` set to the emerald so system-drawn controls match.

**Tasks.** T002 · T003 · T004 · T005 · T006

---

## F16 — Settings & per-book overrides

**What.** Global defaults + per-book overrides.

**Rules.**
- Global: reading typography (size/line-height/serif), default TTS engine + voice, default translation engine + target language, prefetch depths, cache limits, storage usage.
- Per-book: everything above, plus `extraPrompt`, glossary, resume mode.
- Cache controls: purge audio cache, purge translation cache, purge all models, per-item sizes.
- Display mode for translated books: **Translated only** / **Interleaved** (original paragraph above translation, muted) / **Original with tap-to-translate**.

**Acceptance.** Changing a global default does not mutate books that already have an explicit override; storage numbers match the file system within 5 %.

**Tasks.** T029 · T044 · T051 · T052

---

## F17 — Page structure, running heads and PDF chaptering

**What.** Pages become structure, not scenery: a PDF's pages survive extraction, running heads and page numbers stop reaching the reader, and chapters come from the document's own outline where it has one. Field report 2026-11-23 — the owner hears page numbers recited and sees one unbroken text flow.

**Rules.**
- `Paragraph` carries an optional `page`. Old `text.json` files decode with `page = nil` and keep working; adding pages to an existing import is a re-extraction, never a migration guess.
- Page is a display projection ("Page 42 of 380" / "Стор. 42 із 380"). Position identity stays the sentence: `ReadingPosition` and `ProgressStore` never gain a page cursor.
- A line in the top or bottom band of a page is dropped when it is only a number (arabic or roman), matches a page-number shape, repeats in that band across at least three pages, or equals that page's own number. Body lines are never dropped by band rules.
- Chapters come from `PDFDocument.outlineRoot` first, from a heading heuristic second, and from nowhere third — a PDF with no detectable structure imports as one chapter and the import report says so. Boundaries are never inferred from paragraph length.
- A book without pages shows no page label at all rather than "0 of 0".

**Acceptance.** `48 законів влади.pdf` and the technical-analysis PDF contain no page-number-only paragraph and narrate three pages across a chapter break without a header or footer; the technical-analysis PDF shows at least five chapters matching its printed contents; a two-page PDF keeps all its text.

**Edge cases.** Alternating verso/recto heads ("Розділ 3" / "Частина II"); a footer that repeats the chapter title; a wrapped word straddling a page boundary; sentence IDs must stay stable across re-extraction or saved positions break.

Known gaps (scanned PDFs, decorative headings) are tracked in [`10-future-improvements.md`](10-future-improvements.md) as FI-04 and FI-07.

**Tasks.** T062 · T063 · T064

---

## F18 — Narration text normalisation

**What.** The text handed to a TTS engine is speech-ready, not extraction-ready: words broken by line-wrap hyphenation are joined, and Ukrainian numbers are spelled out. Field report 2026-11-23 — "сво- їм" produces a micro-pause, and digits are unreadable to Supertonic 3.

**Rules.**
- De-hyphenation happens where line boundaries are known (PDF and TXT extraction), with a pre-synthesis guard for text already on disk.
- Four things are never de-hyphenated: em/en dashes and post-whitespace dashes (dialogue), hyphens between digits, hyphens before uppercase letters, and hyphens inside a joined word.
- Numbers are spelled for `uk` only; every other language passes through unchanged. Cardinals, decimals and scale-noun agreement are in scope; ordinals, currency, clock times and ranges are documented gaps.
- Normalisation runs **before** the audio cache key is computed, so a cached file always matches what was spoken. Changing the rule is allowed to invalidate the cache.
- Nothing in this stage changes sentence segmentation or sentence count: one sentence in, one sentence out.

**Acceptance.** `сво- їм` is narrated as one word; `61` → "шістдесят один", `4389` → "чотири тисячі триста вісімдесят девʼять" on device with Supertonic 3; `COVID-19` and English books are unchanged; the second play of a sentence is served from cache.

**Edge cases.** Soft hyphens (U+00AD) and non-breaking hyphens (U+2011); `Київ-Могилянська` and `ISO-8859`; feminine numerals ("2 книги" → "дві книги"); leading zeros.

Known gaps (ordinals, currency, times, ranges, full gender agreement) are tracked in [`10-future-improvements.md`](10-future-improvements.md) as FI-01.

**Tasks.** T056 · T057

---

---

## F19 — Paginated reading mode (page flip)

**What.** A reader mode where one screen of text is one page, turned by tap or swipe, counted as `n / M`, and turned automatically while narration plays. Owner decision 2026-11-23: page flip, not page awareness. Roadmap task T065.

**Rules.**
- Pagination is a projection of the same attributed text the continuous reader renders: same fonts, same spacing, deterministic for a given (chapter, text, page size, type settings). Two runs never disagree.
- A sentence→page map is built during layout and is the only answer to "which page is this sentence on" — highlight, cursor, narration and progress all read it.
- Narration turns the page itself when the spoken sentence crosses a boundary, before the highlight lands.
- Repagination (type change, rotation, Dynamic Type) anchors the first visible sentence, never the page number.
- `n / M` is a screen page; a printed page from F17 is shown separately and labelled. The two are never merged or substituted (print-faithful pagination is FI-03).
- Reduce Motion gets an instant page change with no slide; the default reader mode stays continuous.

**Acceptance.** Page count and page breaks are identical across relaunch for the same type settings; concatenating every page's text equals the chapter's text; narration crosses three boundaries with the highlight always on screen; 30 consecutive turns hold 60 fps on the iPhone 14.

**Edge cases.** A token longer than the line (URL, ISBN) must wrap, not clip; the last page of a chapter turns into the next chapter; interleaved translations change measured height and must be part of layout.

**Tasks.** T065

---

---

## F20 — Identity: name, bundle, icon

**What.** The product is **EchoMnema** everywhere a person or a build can see it: home screen, Settings/About, project, module, bundle identifier, docs. It has an icon, which it has never had. Owner decision 2026-11-24 — a full internal rename with a **new bundle ID**, accepting a fresh app container.

**Rules.**
- Name: product and Swift module `EchoMnema`; display name `EchoMnema`; source roots `EchoMnema/` and `EchoMnemaTests/`; project `EchoMnema.xcodeproj`; scheme `EchoMnema`.
- Bundle identifiers: `com.crazychief.echomnema` (app) and `com.crazychief.echomnema.tests`. A new ID is a new container — books, positions, models and audio cache do not carry over.
- The old name survives only in git history and in frozen evidence recorded before the rename; evidence is never rewritten to look consistent.
- The icon is one 1024×1024 PNG with **no alpha**, in the single universal slot; legacy sizes are derived by Xcode, not hand-made.
- The mark lives on charcoal with emerald as its only light. It never sits on an emerald fill, needs 25 % clear space, and is never smaller than 24 pt in-app or 29 pt as an icon.
- Layered `Icon Composer` variants are not in this pass (FI-08).

**Acceptance.** A clean install shows EchoMnema with the chosen icon; the built `Info.plist` reports `CFBundleDisplayName = EchoMnema` and `CFBundleIdentifier = com.crazychief.echomnema`; the full test suite passes under the renamed module; no document refers to the old project path.

**Edge cases.** An alpha-bearing icon is rejected by validation; a stale scheme name breaks every `xcodebuild -scheme` call while Xcode still builds; a stale product in DerivedData can be installed instead of the new build.

**Tasks.** T066 · T067 · T068 · T069

---

## F21 — Optional Zonos 3 Mini narrator

**What.** A third narration engine, downloaded rather than bundled, using Zyphra's ZONOS3-Mini: an 800 M-parameter MoE backbone with ~100 M active per token, one forward pass per frame at 15 frames per second of audio, 44.1 kHz output, Apache-2.0 weights.

**Rules.**
- On device only, behind the existing `TTSEngine` seam. No server dependency, no fallback to a hosted API.
- The install is **1.16 GB** — backbone, `keep2` decoder, speaker encoder and a voice pack. The other 29.7 GB of the upstream repository (PyTorch checkpoints, browser builds, the full-size decoder, the encoder/SSL pair) is never downloaded.
- 44.1 kHz is resampled to the app's 24 kHz at the engine boundary, so playback, cache headers and highlight code stay untouched.
- A book's voice is pinned by a seed derived from book and voice, so timbre does not drift between sentences.
- Never the default narrator until T073 measures it against Supertonic on our own Ukrainian text.
- Co-residency with the translation model is governed by T074 — the two must not both hold their weights blindly.

**Acceptance.** The engine installs from the storage screen, narrates a chapter offline with no audible seam, cancels cleanly, unloads, and survives an hour alongside lookahead translation.

**Edge cases.** A 4 GB device shows the row as incompatible rather than offering it. A corrupted partial download fails its checksum instead of loading. Ukrainian text normalisation is our own stage, not assumed from the model.

**Status.** Postponed 2026-11-27 by owner decision — specified, not scheduled. Investigation: [`11-zonos3-mini-assessment.md`](11-zonos3-mini-assessment.md).

**Tasks.** T070 · T071 · T072 · T073 · T074

---

## Traceability (R → F → T)

| R | F | Tasks |
|---|---|---|
| R1 import | F1, F2 | T009–T016 |
| R2 custom voice | F14 | **deferred** (T047 evidence only; T048–T050 blocked) |
| R3 TTS reads | F9, F10 | T031–T038 |
| R4 translate + read | F11, F12 | T039–T046 |
| R5 download models | F8 | T032, T051 |
| R6 upload/import trained voice | F14 | **deferred** (T048–T050 blocked) |
| R7 gallery | F3, F4 | T017, T023, T024 |
| R8 categorize/tag | F5, F6 | T019, T020 |
| R9 filter | F7 | T021, T022 |
| R10–R12 live/pause/resume | F10, F13 | T035, T036, T028 |
| R13 auto-continue + cursor | F12, F13 | T034, T042, T025, T027 |
| R14 extra prompt | F11 | T041 |
| R15/R16 design | F15 | T002–T006 |
| R17 TTS en+uk | F9 | T031, T033 |
| R18 translation model | F11 | T039, T040, T046 |
| R19 pages | F17 | T062 |
| R20 running heads + PDF chapters | F17 | T063, T064 |
| R21 narration text normalisation | F18 | T056, T057 |
| R22 translation window bound | F11, F12 | T058 |
| R23 search visible without discovery | F7 | T059 |
| R24 import as a header affordance | F1 | T060 |
| R25 player bar clear of the tab bar | F10 | T061 |
| R26 page-flip reading mode | F19 | T065 |
| R27 identity: name and icon | F20 | T066, T067, T068, T069 |
| R28 optional Zonos narrator | F21 | T070–T074 (**postponed**) |
| (enabler) import/read UI | F2, Reader | T025–T030 |
