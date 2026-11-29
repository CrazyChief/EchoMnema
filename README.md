# EchoMnema — specification

An iOS app that reads books to you: import EPUB/TXT/PDF/FB2, narrate on device in English and Ukrainian, translate on the fly with an optional context prompt, and narrate in **your own voice** through a voice trained on the Mac and imported as an ONNX model.

**Status:** specification complete. No code written yet. Nothing here has been built or run; every model and platform claim is sourced in `docs/00-analysis.md` §7, and every model size was read from the Hugging Face API rather than estimated.

**Owner:** Dima · **Started:** 2026-11-20 · **Target:** personal iPhone install (free Apple Account + sideload) · **Rule:** iPhone first — a model is eligible only if its measured footprint fits a real device (`docs/00-analysis.md` §2.3b).

---

## Read in this order

| Doc | What it answers |
|---|---|
| [`docs/00-analysis.md`](docs/00-analysis.md) | What was verified about the platform and the models, what was rejected **and at what measured cost**, the RAM envelope per device class, the risks, and the decisions taken |
| [`docs/01-architecture.md`](docs/01-architecture.md) | Module map, data model, the narration pipeline, engine protocols, performance targets |
| [`docs/02-features.md`](docs/02-features.md) | 16 features with rules, acceptance criteria and edge cases — plus the requirement → task traceability table |
| [`docs/03-design-spec.md`](docs/03-design-spec.md) | The "Ember" design system: tokens, computed contrast ratios, glow, screens, motion, banned patterns, and the divergence log against the visual reference |
| [`design/index.html`](design/index.html) | The rendered design reference — open it in a browser. Canonical for visual composition; `03-design-spec.md` is its implementation half |
| [`roadmap/TASKS.md`](roadmap/TASKS.md) | 55 atomic tasks, phases, critical path, definition of done |
| [`roadmap/`](roadmap/) | One file per task: objective, files, steps, verification |

---

## The stack, in one table

| Layer | Choice | Why this one |
|---|---|---|
| UI | SwiftUI + FlexNative `swiftui-flx` | Every hard part of the app is a C/C++ runtime; native keeps them out of a bridge layer, and the component library was the owner's stated preference |
| TTS (primary) | **Supertonic 3** (ONNX, 31 languages incl. `uk`) | Best quality-per-compute with Ukrainian; official iOS + Swift samples in the repo |
| TTS (fallback) | **Piper** `uk_UA-ukrainian_tts-medium` via sherpa-onnx | **77 MB**, 3 Ukrainian speakers plus an English voice, and the same code path that runs a custom voice |
| Voice (custom) | **Piper VITS fine-tune, trained on the Mac → ONNX imported on the phone** | The only voice path that fits an iPhone. Zero-shot cloning does not: ZONOS3-Mini's runtime assets measure 2.7 GB minimum, 6.6 GB with the cloning encoder (`00-analysis.md` §2.2b) |
| Translation (default) | Apple Translation framework | Free, instant, on device, no download |
| Translation (context-aware) | **Qwen3-1.7B** IQ4_XS via llama.cpp | **964 MB** measured; an instruct LLM, so a free-form context prompt works |
| Translation (quality tier) | **Gemma 4 E2B** Q4_K_M (3.27 GB) or TranslateGemma 4B (≈2.5–3 GB) | Opt-in, ≥ 8 GB devices only; chosen by measurement in T046. E2B is ~3× Qwen3-1.7B, so it is a tier, never a default |
| Parsing | ZIPFoundation + XMLParser + PDFKit | We need text with stable sentence IDs, not paginated layout |
| Persistence | SwiftData + file caches | Structured state in the DB, big purgeable blobs on disk |

Rejected on evidence: **ZONOS3-Mini** (does not fit — measured), XTTS-v2, Chatterbox, Kokoro (no Ukrainian), Readium (too much toolkit for the need), Opus-MT (no prompting).

---

## Decisions taken

Full reasoning in `docs/00-analysis.md` §6. These are settled; changing one is a manifest edit, not a rewrite.

1. **TTS engine of record** — Supertonic 3 primary, Piper always wired as fallback (Supertonic's repo is archived: quality now, no future fixes, and the fallback exists).
2. **Voice** — **custom voice deferred 2026-11-23.** Piper record → train → ONNX import was built and rejected on Ukrainian quality; Supertonic 3 cloning/fine-tune is unproven. Preset voices ship.
3. **Translation default** — Apple for instant plain translation, Qwen3-1.7B for promptable context-aware work, and one RAM-gated quality tier chosen by T046's measurements.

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
| P6 Custom voice | 047–050 | **Deferred 2026-11-23** — desktop gate done, quality rejected; T048–T050 blocked |
| P7 Ops & polish | 051–055 | Settings, storage, performance, sideloading, acceptance |

---

## Out of scope (deliberate)

- DRM removal — unsupported, won't be added.
- OCR for scanned PDFs — detected and refused, not fixed.
- Zero-shot voice cloning on device — impossible within the iPhone memory envelope, and the app says so instead of pretending.
- Sync, accounts, cloud, sharing, analytics, telemetry.
- App Store distribution and paid-account features (push, TestFlight).
- Text-to-speech for languages outside the 31 the TTS model supports.

---

## Constraints that shaped the design

- **iPhone first.** `ramClass` on every model in the manifest; the UI filters by `ProcessInfo.physicalMemory`. This single rule rejected ZONOS3-Mini and demoted Gemma 4 E2B from "small model" to "8 GB tier".
- **The 7-day signature.** Free-account provisioning expires weekly; SideStore refreshes on device. Data survives re-signing — the app is re-provisioned, not reinstalled.
- **No borders.** Verified in FlexNative source: the `.outline` button variant draws a stroke, so it is banned; the `border` token is set equal to the background so any stray stroke is invisible.
- **Two measured contrast corrections** to the visual reference: `accentForeground` on `accent` is 6.08:1 (not 7.4:1) and black on `emeraldDim` is 4.82:1 (not 5.6:1). Both remain AA; `docs/03-design-spec.md` §9 lists them.
- **Sentence is the unit** of cursor, TTS chunk, translation and cache key — that is what makes "the cursor moves" feel right instead of lagging a paragraph behind.
- **Translation must run ahead of the voice**, so it is a prefetch pipeline with a 12-sentence window, not an on-demand call.

---

## Licence

The code, specification and roadmap here are **MIT** — see [`LICENSE`](LICENSE). Use them, fork them, learn from them; keep the copyright notice. Two things sit outside that grant:

- **The name and the marks.** *EchoMnema*, the logo and the app icon are not licensed by MIT. Fork the code freely; do not ship a fork under the same name or mark.
- **The models.** Every model is downloaded at runtime, never bundled, and each carries its own licence — OpenRAIL-M for Supertonic 3, Apache-2.0 for Qwen 3 and ZONOS3-Mini, the Gemma Terms of Use for Gemma 4, CC0-1.0 and MIT for the Piper voices. `EchoMnema/Resources/models.json` records the licence beside every entry and is the authoritative list.

Bundled third-party components — ONNX Runtime, sherpa-onnx, espeak-ng, two Swift packages — are listed with their texts in [`docs/third-party-notices.md`](docs/third-party-notices.md). One of them, espeak-ng, is GPL-3.0, which matters if you distribute a built app rather than the source.
