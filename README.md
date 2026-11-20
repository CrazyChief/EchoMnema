# book_reader — specification

An iOS app that reads books to you: import EPUB/TXT/PDF/FB2, narrate on device in English and Ukrainian, translate on the fly with an optional context prompt, and — if the one risky bet pays off — narrate in a cloned voice.

**Status:** specification complete. No code written yet. Nothing here has been built or run; every model and platform claim is sourced in `docs/00-analysis.md` §7.

**Owner:** Dima · **Started:** 2026-11-20 · **Target:** personal iPhone install (free Apple Account + sideload)

---

## Read in this order

| Doc | What it answers |
|---|---|
| [`docs/00-analysis.md`](docs/00-analysis.md) | What was verified about the platform and the models, what was rejected and why, the risks, and the **3 decisions waiting on you** |
| [`docs/01-architecture.md`](docs/01-architecture.md) | Module map, data model, the narration pipeline, engine protocols, performance targets |
| [`docs/02-features.md`](docs/02-features.md) | 16 features with rules, acceptance criteria and edge cases — plus the requirement → task traceability table |
| [`docs/03-design-spec.md`](docs/03-design-spec.md) | The "Ember" design system: tokens, verified contrast ratios, glow, screens, motion, banned patterns |
| [`roadmap/TASKS.md`](roadmap/TASKS.md) | 55 atomic tasks, phases, critical path, definition of done |
| [`roadmap/`](roadmap/) | One file per task: objective, files, steps, verification |

---

## The stack, in one table

| Layer | Choice | Why this one |
|---|---|---|
| UI | SwiftUI + FlexNative `swiftui-flx` | Every hard part of the app is a C/C++ runtime; native keeps them out of a bridge layer, and the component library was the owner's stated preference |
| TTS (primary) | **Supertonic 3** (ONNX, 31 languages incl. `uk`) | Best quality-per-compute with Ukrainian; official iOS + Swift samples in the repo |
| TTS (fallback) | **Piper** `uk_UA-ukrainian_tts-medium` via sherpa-onnx | 77 MB, actively maintained runtime, guaranteed to work |
| TTS (cloning) | **ZONOS3-Mini** (Apache-2.0, 43 languages, zero-shot) | The only cloning model that also has Ukrainian — **gated by a spike (T047)** |
| Translation (default) | Apple Translation framework | Free, instant, on device, no download |
| Translation (context-aware) | **Qwen3-1.7B** GGUF via llama.cpp | An instruct LLM, so a free-form context prompt works |
| Translation (quality tier) | TranslateGemma 4B | Purpose-built MT, opt-in because it is ~3 GB |
| Parsing | ZIPFoundation + XMLParser + PDFKit | We need text with stable sentence IDs, not paginated layout |
| Persistence | SwiftData + file caches | Structured state in the DB, big purgeable blobs on disk |

Rejected on evidence: XTTS-v2, Chatterbox, Kokoro (no Ukrainian), Readium (too much toolkit for the need), Opus-MT (no prompting).

---

## Three decisions for you

Full context in `docs/00-analysis.md` §6. If you say nothing, I proceed with the recommendation.

1. **TTS engine of record** — Supertonic 3 (better, archived) vs Piper (simpler, maintained). Recommend: Supertonic primary, Piper always wired as fallback.
2. **Voice cloning** — keep it as a 3-day spike with a preset-voice fallback, or cut to v2? Recommend: keep the spike, it is isolated behind the `TTSEngine` protocol.
3. **Translation default** — Apple (instant, no prompt support) vs Qwen3 (context prompt, ~1.1 GB, slower). Recommend: Apple default + per-book override, then decide with task 046's measurements.

---

## Build order

7 phases, 55 tasks. The first slice that produces something you can actually use is **T001 → T002 → T003 → T017 → T033**: a themed app showing a library that speaks Ukrainian.

| Phase | Tasks | Deliverable |
|---|---|---|
| P0 Foundations | 001–008 | Project, design system, schema, app shell |
| P1 Ingestion | 009–016 | Four formats parsed into addressable sentences |
| P2 Library | 017–024 | Grid, categories, tags, filter, search |
| P3 Reader | 025–030 | Tappable sentences, highlight, autoscroll, exact resume |
| P4 TTS & playback | 031–038 | Gapless narration in en + uk, background audio |
| P5 Translation | 039–046 | Translate ahead, speak the translation, cursor follows |
| P6 Voice cloning | 047–050 | Spike gate, then cloned narration or a clean fallback |
| P7 Ops & polish | 051–055 | Settings, storage, performance, sideloading, acceptance |

---

## Out of scope (deliberate)

- DRM removal — unsupported, won't be added.
- OCR for scanned PDFs — detected and refused, not fixed.
- Sync, accounts, cloud, sharing, analytics, telemetry.
- App Store distribution and paid-account features (push, TestFlight).
- Text-to-speech for languages outside the 31 the TTS model supports.

---

## Constraints that shaped the design

- **The 7-day signature.** Free-account provisioning expires weekly; SideStore refreshes on device. Data survives re-signing — the app is re-provisioned, not reinstalled.
- **No borders.** Verified in FlexNative source: the `.outline` button variant draws a stroke, so it is banned; the `border` token is set equal to the background so any stray stroke is invisible.
- **Sentence is the unit** of cursor, TTS chunk, translation and cache key — that is what makes "the cursor moves" feel right instead of lagging a paragraph behind.
- **Translation must run ahead of the voice**, so it is a prefetch pipeline with a 12-sentence window, not an on-demand call.
