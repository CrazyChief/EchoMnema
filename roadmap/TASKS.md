# Roadmap — 74 tasks

Each task is one focused work session: a single objective, the files it touches, numbered steps, and verification you can actually run. Tasks are deliberately small enough that a model with no context beyond its own task file can complete one without guessing.

**Design is not optional.** Every UI task carries a **Design contract** block naming the exact anchors to read in [`../design/index.html`](../design/index.html) — the rendered, canonical visual system — with [`../docs/03-design-spec.md`](../docs/03-design-spec.md) as its implementation half (tokens, computed ratios, SwiftUI mapping, banned patterns). An implementation that satisfies the steps but ignores its design contract is not done.

**Rule:** a task is done when every box under *Verification* is ticked with real output, not when the code compiles.

**Naming.** The product, Swift module and source root are **EchoMnema**; the bundle ID is `com.crazychief.echomnema` and tests live in `EchoMnemaTests/`. Evidence recorded before T066 — every `[x]` verification block, measurement tables, merge-gate and deferral notes, T066 itself, and every file in `docs/evidence/` — keeps the old name and the old bundle ID on purpose: it records what was run then and is not current guidance.

---

## Phase overview

| Phase | Tasks | Count |
|---|---|---|
| P0 — Foundations | 001–008 | 8 |
| P1 — Ingestion | 009–016 | 8 |
| P2 — Library UI | 017–024 | 8 |
| P3 — Reader | 025–030 | 6 |
| P4 — TTS & playback | 031–038 | 8 |
| P5 — Translation | 039–046 | 8 |
| P6 — Custom voice | 047–050 | 4 (deferred) |
| P7 — Ops & polish | 051–055 | 5 |
| P8 — Narration quality | 056–058 | 3 |
| P9 — Library and player chrome | 059–061 | 3 |
| P10 — Pages and PDF structure | 062–065 | 4 |
| P11 — Identity | 066–069 | 4 |
| P12 — EchoMnema narrator (**postponed**) | 070–074 | 5 |

---

## P0 — Foundations

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [001](001-xcode-project-and-skeleton.md) | Create the Xcode project and folder skeleton | — | 002, 007, 066 |
| [002](002-add-flx-foundation.md) | Add the FlexNative design-system foundation | 001 | 003, 005 |
| [003](003-ember-theme-preset.md) | Create the FLXTheme+Ember preset (charcoal + emerald + milk) | 002 | 004, 068 |
| [004](004-shadow-token.md) | Add the FLXShadow token and `.flxShadow` modifier | 003 | — |
| [005](005-flx-components-batch-1.md) | Install FLX components: button, card, badge, tab view | 002 | 006, 008 |
| [006](006-flx-components-batch-2.md) | Install the remaining FLX components | 005 | 008 |
| [007](007-swiftdata-schema.md) | Define the SwiftData model layer | 001 | 008, 009 |
| [008](008-app-shell.md) | Build the app shell: tabs, navigation, theme application | 005, 006, 007 | — |

## P1 — Ingestion

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [009](009-document-abstraction.md) | Define BookDocument, SentenceID and the canonical text format | 007 | 010, 011, 012, 013, 014, 015 |
| [010](010-encoding-detector.md) | Implement encoding detection and override | 009 | 011, 012, 013 |
| [011](011-txt-importer.md) | Implement the TXT importer | 009, 010 | 016 |
| [012](012-epub-importer.md) | Implement the EPUB importer (EPUB 2 + 3) | 009, 010 | 016 |
| [013](013-fb2-importer.md) | Implement the FB2 importer | 009, 010 | 016 |
| [014](014-pdf-importer.md) | Implement the PDF importer with scanned-PDF detection | 009 | 016, 062 |
| [015](015-sentence-segmenter.md) | Implement the en/uk sentence segmenter | 009 | 016 |
| [016](016-import-service.md) | Wire the import pipeline end to end | 011, 012, 013, 014, 015 | 017, 025, 054, 056, 062 |

## P2 — Library UI

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [017](017-library-grid.md) | Build the library grid with generated covers | 016 | 018, 023, 024, 060 |
| [018](018-metadata-editor.md) | Add the book detail screen and metadata editor | 017 | 019, 020 |
| [019](019-categories-crud.md) | Categories: create, rename, reorder, assign | 018 | 021 |
| [020](020-tags-crud.md) | Tags with inline creation and autocomplete | 018 | 021 |
| [021](021-filter-bar.md) | Compose category × tag × completion filters | 019, 020 | 022 |
| [022](022-library-search.md) | Search across title, author, tags, category | 021 | 059 |
| [023](023-sort-and-recent.md) | Sorting and "continue listening" surface | 017 | — |
| [024](024-library-states.md) | Empty, loading, error and toast states | 017 | — |

## P3 — Reader

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [025](025-reader-view.md) | Render a chapter as tappable, highlightable sentences | 016 | 026, 027, 029 |
| [026](026-chapter-navigation.md) | Chapter list, next/previous chapter, jump | 025 | 028 |
| [027](027-highlight-and-autoscroll.md) | Active-sentence highlight, autoscroll, follow mode | 025 | 028, 030, 065 |
| [028](028-progress-resume.md) | Persist and resume exact position | 026, 027, 030 | — |
| [029](029-typography-controls.md) | Reading typography controls | 025 | 065 |
| [030](030-read-along-pairing.md) | Pair audio position with the sentence model | 027 | 028, 031 |

## P4 — TTS & playback

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [031](031-tts-protocol.md) | Define TTSEngine and a fake engine | 030 | 032, 039 |
| [032](032-model-registry.md) | Model manifest, downloader, checksum and the model manager screen | 031 | 033, 040, 051 |
| [033](033-piper-engine.md) | Implement the Piper/sherpa-onnx TTS engine (uk + en) | 032 | 034, 038, 047 |
| [034](034-synthesis-queue.md) | Sentence queue: chunking, prefetch, cancellation, cache | 033 | 035, 045 |
| [035](035-audio-graph.md) | Gapless audio graph and the transport | 034 | 036, 037 |
| [036](036-now-playing.md) | Background audio, the Now Playing sheet and remote commands | 035 | 061 |
| [037](037-rate-and-voice.md) | Speaking rate and voice selection | 035 | 038, 051 |
| [038](038-supertonic-engine.md) | Implement the Supertonic 3 engine (primary TTS) | 033, 037 | — |

## P5 — Translation

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [039](039-translation-protocol-apple.md) | Define TranslationEngine and wire the Apple framework | 031 | — |
| [040](040-llama-runner.md) | Run Qwen3 GGUF on device via llama.cpp | 032 | 041 |
| [041](041-prompt-builder.md) | Build the translation prompt and glossary | 040 | 042 |
| [042](042-translation-prefetcher.md) | Lookahead prefetcher with priorities and cancellation | 041 | 043, 044 |
| [043](043-translation-cache.md) | Persistent translation cache | 042 | 052 |
| [044](044-display-modes.md) | Translation display modes and the translate toggle | 042 | 045, 051 |
| [045](045-translate-and-speak.md) | Integrate translation into the narration pipeline | 034, 044 | 046, 053, 058 |
| [046](046-quality-bakeoff.md) | Bake off the translation engines with numbers | 045 | — |

## P6 — Custom voice

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [047](047-voice-finetune-gate.md) | GATE (desktop): fine-tune a Piper voice and load it on the device | 033 | 048 |
| [048](048-voice-corpus-capture.md) | Corpus capture and export for training — blocked/deferred | 047 | 049 |
| [049](049-custom-voice-import.md) | Import a trained ONNX voice and expose it to TTS — blocked/deferred | 048 | 050 |
| [050](050-custom-voice-e2e.md) | End-to-end custom narration and graceful fallback — blocked/deferred | 049 | — |

## P7 — Ops & polish

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [051](051-settings-screen.md) | Build the settings screen | 032, 037, 044 | 052, 055, 069 |
| [052](052-storage-manager.md) | Storage accounting and cache purges | 043, 051 | 053, 055 |
| [053](053-performance-pass.md) | Performance and memory pass on device | 045, 052, 056, 057, 058, 059, 060, 061, 062, 063, 064, 065 | 055 |
| [054](054-sideload-ops.md) | IPA export and sideloading workflow | 016, 066 | 055 |
| [055](055-acceptance-walkthrough.md) | Acceptance walkthrough: every requirement verified | 051, 052, 053, 054, 056, 057, 058, 059, 060, 061, 062, 063, 064, 065, 066, 067, 068, 069 | — |

**P6 status 2026-11-23:** 047 done as a historical desktop gate; **048–050 blocked/deferred**. 053 no longer waits for 050 — it now waits on the P8–P10 field fixes instead, so performance is measured on the fixed build.

## P8 — Narration quality

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [056](056-hyphen-wrapped-words.md) | Join words split across a line break | 016 | 053, 055, 057 |
| [057](057-ukrainian-number-words.md) | Speak Ukrainian numbers as words | 056 | 053, 055 |
| [058](058-translation-window.md) | Translate only the reading window, never the chapter | 045 | 053, 055 |

## P9 — Library and player chrome

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [059](059-search-field-visible.md) | Make the library search field visible without discovery | 022 | 053, 055 |
| [060](060-import-fab.md) | Move import into the header as a floating action button | 017 | 053, 055, 061 |
| [061](061-mini-player-docked.md) | Dock the mini player above the tab bar and let it be dismissed | 036, 060 | 053, 055 |

## P10 — Pages and PDF structure

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [062](062-page-model.md) | Make pages first-class: persist them and surface them | 014, 016 | 053, 055, 063, 064, 065 |
| [063](063-strip-running-heads.md) | Remove running heads, footers and page numbers by page zone | 062 | 053, 055 |
| [064](064-pdf-chapters.md) | Detect real chapters in a PDF | 062 | 053, 055 |
| [065](065-paginated-reader.md) | Add a paginated reading mode with page turning | 062, 027, 029 | 053, 055 |


## P11 — Identity

The project and app are **EchoMnema** (Echo + μνήμη, memory). Owner decision 2026-11-24: full internal rename with a **new bundle ID** `com.crazychief.echomnema`, accepting that the phone sees a new app — imported books, reading positions, the ~1 GB model set and the audio cache do not carry over. The app has never had an icon (`AppIcon.appiconset` declares a 1024 slot and contains no image), so the logo arrives with the rename.

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [066](066-rename-build-identity.md) | Rename the build identity to EchoMnema and change the bundle ID | 001 | 054, 055, 067, 068 |
| [067](067-rename-docs-and-scripts.md) | Sweep the new name through docs, roadmap and scripts | 066 | 055 |
| [068](068-logo-concepts.md) | Render three logo directions for the owner to pick | 066, 003 | 055, 069 |
| [069](069-ship-icon.md) | Ship the chosen icon and the in-app mark | 068, 051 | 055 |

---

## P12 — EchoMnema narrator (ZONOS3-Mini) — **POSTPONED**

Specified 2026-11-27, deliberately **not started**. Owner decision the same day: the app has visible inconsistencies to fix first, and nothing here is implemented until that pass is finished and the identity tasks (066–069) have landed. The investigation behind these five tasks is [`../docs/11-zonos3-mini-assessment.md`](../docs/11-zonos3-mini-assessment.md), the feature is F21.

The model is a **1.16 GB download, not the 30.9 GB repository**, and it runs through a C++/ggml engine with a Metal backend that has no iOS target upstream — we would own that port. **T073 is a gate:** if Zonos does not beat Supertonic on Ukrainian text, the row stays opt-in and 074 closes unfunded.

| # | Task | Depends on | Unblocks |
|---|---|---|---|
| [070](070-zonos3-build-pipeline.md) | Build the Zonos3 iOS engine: a reproducible `xcframework` | 001 | 071, 072 |
| [071](071-zonos3-engine.md) | `Zonos3Engine`: narrate through the C surface | 070 | 073, 074 |
| [072](072-zonos3-model-row.md) | Model row, voice pack and notices | 070 | 073 |
| [073](073-zonos3-quality-bakeoff.md) | GATE: does Zonos actually sound better here? | 071, 072 | 074 |
| [074](074-zonos3-memory-policy.md) | Memory and thermal policy for a second resident model | 071, 073 | — |

## Field fixes (2026-11-23)

Nine tasks from listening to real Ukrainian books on the owner's iPhone 14 (iOS 27.2.1). Each one names the cause in the code, not just the symptom — the diagnosis was done before the task was written:

| Reported | Cause | Task |
|---|---|---|
| No pages; one continuous spread of text | `PdfImporter` drops `0..<pdf.pageCount` after extraction; `Paragraph` has no page. Owner chose **page flip**, so the model (062) is followed by a paginated mode (065) | 062, 065 |
| Running heads and page numbers are narrated | `repeatedLines` only drops lines appearing on >60 % of pages; page numbers are unique per page | 063 |
| No chapters in PDFs | `PdfImporter` emits one chapter titled after the filename | 064 |
| Search invisible until you tap where it is | `LibrarySearchField` is `Color.clear.frame(height: 0)` + `.searchable`; iOS 26+ collapses that anchor | 059 |
| Import button eats the bottom of the screen | full-width `ImportButton` in a bottom `VStack` | 060 |
| Player bar covers the tab bar | `.safeAreaInset(edge: .bottom)` on the `TabView`; iOS 26+ floats the tab bar over content | 061 |
| Micro-pause inside `сво- їм` | PDF line join keeps the wrap hyphen | 056 |
| Digits read badly (Supertonic 3, `uk`) | no number-to-words stage before synthesis | 057 |
| Translation translates the whole document | `ReaderView` awaits `prefetcher.awaitNext` for every sentence of the chapter, and a PDF is one chapter | 058 |

Order matters here: 062 gates 063, 064 and 065 (you cannot strip a band, split chapters or paginate without pages), and 060 gates 061 (the bar takes the slot the import button frees). 053 and 055 wait for all ten.

**Decisions (2026-11-23, owner):** reading is **page-flip**, not page-awareness (062 model + 065 mode) · numbers cover cardinals, decimals, scale pluralisation and the `одна/дві` suffix heuristic only · **EPUB/FB2 stay untouched** until a file misbehaves · every deferral is logged, dated, in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md).

---

## Execution order (from 2026-11-24)

Implemented: **001–053** (047 a historical gate; **048–050 blocked**, do not start). Remaining work is the identity pass, then the two ops tasks.

**Identity — in this order**
1. **066** rename the build identity — folders, project, module, bundle ID. Everything else waits on it; nothing else can even be named correctly before it.
2. **067** sweep docs, roadmap and scripts — may run any time after 066, independent of the logo.
3. **068** render the three logo directions → **owner picks**. This is a stop-and-decide gate: 069 must not start without a recorded choice.
4. **069** ship the chosen icon and the in-app mark.

**Ops**
5. **054** sideload and refresh docs — needs the new bundle ID, so it runs after 066 (a doc written against the pre-rename bundle ID would be wrong on the first line).
6. **055** acceptance walkthrough — covers **R1–R27** and now includes the home-screen identity check: the app appears as EchoMnema with the chosen icon.

**Postponed — do not start (owner decision, 2026-11-27)**
7. **070–074** the Zonos 3 Mini narrator. Specified, linked and deliberately unscheduled: the owner is fixing app inconsistencies first. When it does start: 070 → (071 ∥ 072) → **073 gate** → 074.

## Critical path

The shortest chain that determines when a book can be listened to end to end:

```
001 project
002 add FLX foundation
003 ember theme
004 shadow + design lint
007 SwiftData schema
008 app shell
009 BookDocument
010 encoding
012 EPUB import
016 import service
017 library grid
018 book detail
025 reader view
027 highlight + autoscroll
030 playback timeline
031 TTSEngine protocol
032 model registry + manager screen
033 Piper engine
034 synthesis queue
035 audio graph
036 background audio + Now Playing sheet
039 translation protocol
041 prompt builder
042 prefetcher
045 translate + speak
056 hyphen-wrapped words
057 Ukrainian number words
058 translation window
062 pages
063 running heads
064 PDF chapters
065 paginated reader
053 performance pass
066 rename to EchoMnema
069 icon
055 acceptance
```

Everything else either feeds this chain or can run in parallel:

- **Parallel track A (library):** 019 → 020 → 021 → 022 → 023 → 024
- **Parallel track B (readers):** 013 FB2 and 014 PDF after 010; 015 segmenter before 012 depends on it in practice
- **Parallel track C (custom voice): DEFERRED 2026-11-23.** 047 ran its desktop Piper gate and missed on quality; the owner rejected Piper for Ukrainian narration. 048–050 are blocked, not merged, and wait on a new Supertonic 3 cloning/fine-tune feasibility gate. Do not start them or ask for more Piper corpus.
- **Parallel track D (docs/ops):** 054 and 055 can be written long before the app is finished

---

## Definition of done (project level)

1. `docs/09-acceptance.md` (task 055) has a recorded pass for every requirement R1–R27, **including the five-dimension design review**.
2. A CP1251 Ukrainian novel is imported, translated to English (or read directly), and listened to for 30 minutes with the screen locked, resuming exactly where it stopped after a force-quit.
3. The app reinstalls and re-signs on the owner's iPhone by following `docs/08-install-and-refresh.md` alone.
4. Every model in `models.json` carries a `ramClass` that task 053 confirmed by measurement — no capability is offered on a device class where it does not fit.
5. `Scripts/design-lint.sh` (task 004) is a build phase and passes on a clean build.
6. Every deliberate deferral has a dated entry in [`../docs/10-future-improvements.md`](../docs/10-future-improvements.md) — no deferral lives only in a commit message or a task note.

---

## If you only do five tasks

`001 → 002 → 003 → 017 → 033` — a themed app that shows a library and speaks Ukrainian. That single slice de-risks the design system, the persistence layer and the entire audio path, which is 80 % of what can go wrong.
