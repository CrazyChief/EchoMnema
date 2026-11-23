# 00 — Analysis: on-device multilingual audiobook reader for iOS

**Project:** `book_reader` — personal iOS app: import books, read them aloud, translate on the fly, narrate in your own voice.
**Date:** 2026-11-20 · **Revised:** 2026-11-20 (model re-selection, iPhone-first rule)
**Target:** iPhone, personal install (free Apple Account + sideload), single user = owner.

> **Governing rule added after review: iPhone first.** A model is eligible only if its *measured* resident footprint fits a real device alongside the app, the audio graph and the other engine. "Small" is not a parameter count; it is GB at runtime. Every number in §2.2b and §2.3 is a file size read from the Hugging Face API, not an estimate.

---

## 1. Requirement inventory (as given)

| # | Requirement | Kind | Feature ID |
|---|---|---|---|
| R1 | Import `.epub`, `.txt`, `.pdf`, `.fb2` | capability | F1, F2 |
| R2 | Clone a voice | capability | F14 |
| R3 | TTS reads the book aloud | capability | F9, F10 |
| R4 | Translation + TTS reads the translated version | capability | F11, F12 |
| R5 | Download TTS and translation models | capability | F8 |
| R6 | Upload a cloned voice for later TTS use | capability | F14 |
| R7 | Gallery of books | UI | F3, F4 |
| R8 | Categorise and tag books | UI + data | F5, F6 |
| R9 | Filter by category and tag | UI + query | F7 |
| R10 | Listen live | playback | F9, F10 |
| R11 | Pause | playback | F10 |
| R12 | Resume | playback | F10, F13 |
| R13 | Auto-continue reading/translation; cursor moves | pipeline | F9, F12, F13 |
| R14 | Extra prompt for translation ("context aware") | capability | F11 |
| R15 | Dark charcoal theme; emerald primary CTA w/ black text; milk secondary w/ black text; no borders; emerald shadows | design | F15 |
| R16 | Use FlexNative SwiftUI component library *if* Swift/SwiftUI | design | F15 |
| R17 | TTS supports English **and** Ukrainian, on iOS | constraint | F9 |
| R18 | Translation model: small, reliable, promptable, on iOS | constraint | F11 |

Nothing in the brief is optional. R2/R6 is the only requirement with no clean off-the-shelf answer — see §2.2b and §4.

---

## 2. Platform reality check (verified, not assumed)

Facts below were read from primary sources. Anything unverified is labelled **UNVERIFIED** and must be proven in a task before it is depended on.

### 2.1 Sideloading a personal app without a paid account

| Fact | Source |
|---|---|
| Provisioning profile from a free ("Personal Team") account **expires 7 days** after issuance; rebuild + reinstall required | Apple — *About your developer account* (`developer.apple.com/help/account/basics/about-your-developer-account`) |
| Max **3 apps** signed at once; roughly **10 new App IDs per rolling week** | Apple developer docs, corroborated by `builds.io` guide (2026) |
| iOS 16+ requires **Developer Mode** enabled on device before a development-signed build installs | `betadrop.app` free-account summary |
| **SideStore** refreshes signatures on-device through a local VPN — no computer needed after one-time pairing | `builds.io` sideload guide; r/sideloaded guides |
| AltStore auto-refresh needs AltServer running on a machine on the same network | `techybuff.com` / `inforiver.org` guides |
| Push, Sign in with Apple, TestFlight are unavailable on a free account | Apple docs (as supplied by owner) |

**Consequences:** no push, no background server, no App Store. Background *audio* playback is a normal iOS capability (`UIBackgroundModes: audio`) and works under free provisioning. The 7-day refresh is the only operational tax — mitigated by SideStore (D6). App data survives a refresh; a lapsed profile means the app will not launch until re-signed.

### 2.2 TTS on-device, English + Ukrainian (R17)

| Candidate | Ukrainian? | Voice cloning? | Runtime / iOS path | Verdict |
|---|---|---|---|---|
| **Supertonic 3** (Supertone, 99M) | **Yes** — `uk` in the 31-language list (`en, bg, cs, da, de, el, es, et, fi, fr, hi, hr, hu, id, it, ko, ja, lt, lv, nl, pl, pt, ro, ru, sk, sl, sv, tr, **uk**, vi, ar`) | **No** — preset voice *styles* (10 voices, "263 voices across scenes/emotions" in the demo) | ONNX Runtime; repo ships **official `ios/` and `swift/` sample folders** | **Primary engine.** Best quality-per-compute for uk |
| **Piper VITS** `uk_UA-ukrainian_tts-medium` | **Yes** (3 speakers) | **Only via offline fine-tune** → the tuned voice is a drop-in ONNX (see §2.2c) | 76.7 MB `.onnx` + `tokens.txt`; **sherpa-onnx has a Swift TTS API and iOS SwiftUI demo** | **Fallback engine — and the delivery vehicle for a custom voice** |
| ~~**ZONOS3-Mini**~~ | Yes (43 languages incl. `uk`) | Yes (zero-shot) | GGML runtime exists | **REJECTED — does not fit an iPhone.** Measured sizes in §2.2b |
| Coqui **XTTS-v2** | **No** — 17 languages, uk absent | Yes | — | **Rejected** (kills the obvious choice) |
| **Chatterbox** Multilingual | **No** — 23 languages, uk absent | Yes | — | **Rejected**; archived Aug 2026 |
| **Kokoro-82M** | **No** — 8 languages | No | — | **Rejected** |
| Apple `AVSpeechSynthesizer` | uk voice presence **UNVERIFIED** on iOS 26 | No | Zero cost | Dev stub only; not the voice engine |

Supertonic 3 caveat: the GitHub repo was **archived 2026-09-09** (read-only). Weights are OpenRAIL-M, sample code MIT. Frozen is acceptable for a personal reader — the trade is "no future fixes" for "smallest, highest-quality uk-capable ONNX model with a working iOS sample". Piper stays wired as the escape hatch.

### 2.2b Why there is no on-device cloning engine — measured, not argued

`Zyphra/ZONOS3-Mini` is genuinely small in parameters (**0.9 B total, ~100 M active**) and genuinely covers Ukrainian. The parameter count is irrelevant, because the *runtime asset set* is what has to sit in RAM. File sizes from the HF API:

| Asset | Size | Needed for |
|---|---|---|
| `gguf/backbone-ptq.gguf` | **632 MB** | the LM itself |
| `gguf/zac.gguf` | **2 098 MB** | the ZAC audio codec — **required to decode audio at all** |
| `gguf/zac-encoder.gguf` | **3 848 MB** | encoder branch — required for **zero-shot cloning** from a reference clip |
| `gguf/edit/accents.gguf` | 245 MB | accent control (optional) |
| `autoencoder/generator.pt` (torch) | 7 592 MB | reference/training path, not deployable |

So the *minimum* deployable set is **≈2.7 GB** (codec + backbone) for preset voices, and **≈6.6 GB** if the cloning encoder is needed — before the translation model, the app, the sentence cache and AVAudioEngine buffers. On a 6 GB iPhone the app's practical budget is roughly 2–3 GB; on 8 GB, 4–5 GB. The conclusion is not a matter of taste: **a 2.7–6.6 GB TTS stack plus a 1–3 GB translator does not fit**, and there is no published iOS build to make the question moot.

The lesson generalises: for on-device TTS, the *codec* dominates, not the LM. Any future zero-shot candidate must be sized by its full runtime asset set, not its parameter count.

### 2.2c The cloning path that does fit: train on the Mac, infer on the phone

Piper is a VITS model exported to ONNX. Fine-tuning is documented upstream (`OHF-Voice/piper1-gpl/docs/TRAINING.md`): a `wav|text` CSV, fine-tune from an existing checkpoint (it does **not** have to be the same language), then export ONNX. The output for a `medium` voice is ~60–80 MB — smaller than the stock Ukrainian voice already shipping.

- **Inference on device:** the fine-tuned `.onnx` + `tokens.txt` is loaded by the *same* sherpa-onnx VITS code path as any Piper voice. No new runtime, no new memory class, zero risk to the iOS app.
- **Training off device:** one-time, on the Mac, from 20–30 minutes of clean single-speaker Ukrainian. Upstream reports fine-tuning on consumer hardware (`≥8 GB VRAM` reported; ~1 h of audio is the usual minimum for acceptable timbre, from-scratch is ~10×).
- **Honest expectations:** a personal fine-tune gives recognisable timbre, not studio cloning. It will not match ZONOS3 quality — but it is *deliverable*, which ZONOS3 is not.
- **Unknown, to be proven:** VITS fine-tuning on Apple Silicon (MPS/CPU) is **UNVERIFIED** here — upstream's reported runs are CUDA. This is gate G6 in T047, and it is a *desktop* gate, so failing it costs nothing on iOS.

R2 "clone a voice" and R6 "upload the cloned voice" are therefore satisfied as **record → train → import**, with the phone doing only inference. That is a redefinition of the feature, and it is stated plainly in the UI (design spec §5.7).

### 2.3 Translation on-device, promptable, small (R18)

| Candidate | uk coverage | Promptable? | **Measured footprint** | Role |
|---|---|---|---|---|
| **Apple Translation framework** (iOS 18+) | Ukrainian added to Apple Translate 2023; probe `LanguageAvailability` at runtime — **never assume** | **No** — fixed session, no custom prompt | 0 (system models, per-pair download) | **Default fast path** for plain translation |
| **Qwen3-1.7B** | Yes — Qwen3 covers **119 languages/dialects** (arXiv 2505.09388) | **Yes** — instruct LLM, free-form context prompt works natively | **0.96 GB** (UD-IQ4_XS) · ~1.1 GB (Q4_K_M) | **Primary context-aware translator** |
| **Qwen3-0.6B** | Same family | Yes | ~0.4 GB | Low-memory tier (≤6 GB devices) |
| **Gemma 4 E2B** (`lmstudio-community/gemma-4-E2B-it-GGUF`) | 140+ languages claimed for the family; `uk` **not named explicitly** in the card → verify in T046 | **Yes** — native system-role support, configurable thinking (must be **off** for translation latency) | **3.27 GB** (Q4_K_M) · 3.67 GB (Q6_K) · +941 MB mmproj if multimodal is wanted | **Opt-in quality tier on 8 GB devices only** |
| **TranslateGemma 4B** | `uk` present in the 55-language set | Purpose-built MT; narrower instruction channel | ≈2.5–3 GB Q4 | Alternative quality tier; also 8 GB only |
| Opus-MT `en-uk` (Marian) | Yes | No | ≈300 MB | Rejected — no prompting, worse fluency than Qwen3 at similar cost |

**On Gemma 4 E2B specifically** (this was an open question): "E2B" means *effective* 2 B parameters, but the released checkpoint tags **5.1 B** total with a **4 GB minimum system memory** in LM Studio. Its Q4_K_M file is **3.27 GB** — about **3× Qwen3-1.7B** and *larger* than TranslateGemma 4B's Q4. It is a fine model; it is not a small one. On an 8 GB iPhone it can be offered as a deliberate quality download; on 6 GB it must be hidden, not merely discouraged.

**Decision: three tiers behind one protocol (F11).** Apple = instant/plain (no prompt), Qwen3-1.7B = context-aware default, and a quality tier (Gemma 4 E2B **or** TranslateGemma 4B, whichever wins T046) that is RAM-gated. This satisfies "small and reliable enough" and "supports extra prompting" without betting the app on one runtime.

### 2.3b The RAM envelope (the actual constraint)

| Device RAM | Practical app budget | Fits comfortably | Fits with care | Must be hidden |
|---|---|---|---|---|
| 6 GB (13/14, SE-class) | ~2–3 GB | Piper 77 MB + Qwen3-0.6B | Qwen3-1.7B IQ4 if TTS is Piper | Gemma 4 E2B, TranslateGemma 4B, Supertonic + 1.7B together |
| 8 GB (15 Pro / 16 Pro) | ~4–5 GB | Supertonic + Qwen3-1.7B | Gemma 4 E2B Q4_K_M alone | — |

The manifest carries a `ramClass` per model; the UI filters by `ProcessInfo.processInfo.physicalMemory` and a "Show all" override exists for exactly one purpose: refusing loudly rather than crashing. Measured in T053.

### 2.4 Document parsing

| Format | Chosen approach | Why |
|---|---|---|
| EPUB | `ZIPFoundation` → `container.xml` → OPF → spine → XHTML → text | We need **plain text with stable sentence IDs**, not paginated layout. Readium Swift Toolkit (BSD-3) is a rendering/publication toolkit; it would add a large dependency we do not consume |
| FB2 | `XMLParser` over `<body>`/`<section>`, strip `<binary>` images | FB2 is XML; often **windows-1251** — encoding detection mandatory |
| PDF | `PDFKit` `PDFPage.string` | Free; zero-text pages → **scanned PDF**, refused with a clear message (OCR out of scope) |
| TXT | Encoding sniff (BOM → UTF-8 → CP1251 → UTF-16) | Ukrainian books are frequently CP1251 |

### 2.5 Runtimes / dependencies

| Need | Choice | Note |
|---|---|---|
| ONNX inference (Supertonic, Piper, custom voice) | ONNX Runtime Mobile via **sherpa-onnx** | sherpa-onnx wraps ONNX Runtime **and** VITS/Piper TTS with a Swift API and ships an iOS SwiftUI TTS sample; a fine-tuned Piper voice is a drop-in |
| Small LLM (Qwen3 / Gemma GGUF) | `llama.cpp` via `mattt/llama.swift` (SPM, prebuilt XCFramework) **or** MLX-Swift | llama.swift follows upstream via SPM versioning — lowest integration cost |
| ZIP / XML | ZIPFoundation, Foundation `XMLParser` | No third-party XML layer needed |
| Persistence | SwiftData (iOS 17+) | Books/chapters/tags/progress; caches as files keyed by content hash |
| UI | SwiftUI + FlexNative `swiftui-flx` | See `03-design-spec.md` |

MLX note: MLX-Swift works on device but **not in the simulator** (no GPU emulation) — all LLM work is tested on hardware.

---

## 3. Architecture decision records

**D1 — Native SwiftUI, not Flutter/React Native.**
Every hard part of this app is a C/C++ runtime: ONNX TTS, llama.cpp. In Flutter/RN each becomes a platform channel plus a duplicated Swift layer, and background audio + Now Playing still land in Swift. Native also keeps FlexNative applicable (R16). Cost: iOS-only — acceptable.

**D2 — Sentence is the unit of work.** Cursor, highlight, TTS chunk, translation unit and cache key are all the **sentence**. Paragraph-level chunks make the cursor coarse (a paragraph can be 30 s of audio); word-level makes the LLM and TTS scheduler chatty. This is what makes R13 feel correct.

**D3 — Translation is a prefetch pipeline, not an on-demand call.** A reader consumes text at speaking speed; translation must stay *ahead*. A lookahead worker keeps N sentences translated beyond the cursor; below a low-water mark it blocks playback rather than stalling mid-sentence.

**D4 — Models are data, not bundled resources.** Every model is a downloadable asset with URL, byte size, SHA-256, licence, **RAM class** and language list, described in a manifest (F8). The app never assumes a model exists; it prompts, downloads, verifies, activates.

**D5 — Storage split.** SwiftData for structured state; file system for book source, extracted text, generated audio and model weights. Everything cached is purgeable and re-derivable.

**D6 — Distribute via SideStore; AltStore is the fallback.** SideStore refreshes the 7-day signature on-device.

**D7 — iPhone first: capability is gated by measured memory, not by model marketing.** *(new)* No engine enters the manifest without a measured resident footprint and a `ramClass`; no feature is exposed on a device class where it cannot run. This rule is what rejected ZONOS3-Mini and demoted Gemma 4 E2B, and it will govern every future model swap.

**D8 — Voice cloning is a two-machine workflow — DEFERRED 2026-11-23.** The
Piper VITS fine-tune path was built and measured, but the owner rejected its
Ukrainian quality for narration (T047: 7/10 novel sentences at 25 min; T048
owner probe ~0.32 WER at 15 min). No custom voice ships. The next candidate is
Supertonic 3, but its archived public material exposes preset styles only; a new
desktop gate must prove cloning or fine-tuning before T048–T050 resume.

---

## 4. Risk register

| ID | Risk | Severity | Mitigation |
|---|---|---|---|
| **RK1** | **Custom-voice quality — realised.** Zero-shot on-device cloning is impossible (§2.2b). The Piper fine-tune path was built and missed the owner's quality bar; Supertonic 3 has no public cloning/fine-tune recipe yet | **High** | **Custom voice deferred 2026-11-23.** Preset voices ship; T048–T050 blocked, T053 does not depend on them. Re-open only after a Supertonic 3 feasibility gate |
| RK2 | Memory: LLM + TTS + audio buffers on a 6 GB iPhone | **High** | `ramClass` gating (§2.3b), 0.6 B tier, `didReceiveMemoryWarning` unload, never both engines hot for long; measured in T053 |
| RK3 | Supertonic 3 is archived | Medium | Pin the revision; Piper fallback implemented first (T033); manifest swaps engines without app change |
| RK4 | 7-day profile expiry interrupts a long book | Medium | SideStore refresh; position persisted every sentence; ops doc states a lapsed profile blocks launch |
| RK5 | On-the-fly translation slower than speaking rate | Medium | Lookahead ≥ 60 s of audio; prefetch starts before play; Apple tier as instant fallback |
| RK6 | Scanned PDFs yield no text | Low | Explicit detection + refusal, never a silent empty chapter |
| RK7 | **Language-pair mismatch:** translation covers 55–140+ languages, TTS 31 | Medium | Target picker lists only the **intersection** with the active TTS model |
| RK8 | CP1251/Cp866 TXT & FB2 mojibake | Low | Encoding sniff + manual override in the metadata editor |
| **RK9** | **Gemma 4's Ukrainian is claimed ("140+ languages"), not verified** | Low | T046 bake-off decides the quality tier with 20 fixed sentences; the tier stays opt-in until it wins |

---

## 5. Assumptions (flag if wrong)

1. Books are DRM-free. No DRM support, no circumvention.
2. Personal, single-user install. No accounts, sync, sharing or analytics.
3. Reading is English → Ukrainian (or English → English) primarily; source/target stay configurable per book.
4. One device family: iPhone (iPad layout is a bonus).
5. Voice work is for **the owner's own voice**; all training input is his own recording.
6. The owner has a Mac. The one-time Piper fine-tune was tried and rejected on Ukrainian quality; custom voice is deferred, so R2/R6 are not in this release.

---

## 6. Decisions (answered 2026-11-20, with the consequence of each)

| # | Question | Outcome |
|---|---|---|
| **Q1** | TTS engine of record | **Supertonic 3 primary, Piper fallback** — unchanged; both fit, both ship in P4 |
| **Q2** | Voice cloning | **Deferred 2026-11-23.** ZONOS3-Mini rejected (does not fit, §2.2b). Piper train-on-Mac path built; owner rejected Ukrainian quality. Supertonic 3 cloning/fine-tune unproven — new desktop gate required before T048–T050 |
| **Q3** | Translation default | **Apple by default, Qwen3-1.7B for promptable translation**, quality tier RAM-gated. TranslateGemma 4B vs **Gemma 4 E2B** is decided by measurement in T046 — E2B is 3.27 GB, so it is a tier, not a default |

---

## 7. Sources

- Apple, *About your developer account* — `https://developer.apple.com/help/account/basics/about-your-developer-account`
- Supertone, `Supertone/supertonic-3` (31 languages incl. `uk`, OpenRAIL-M) — `https://huggingface.co/Supertone/supertonic-3`; iOS/Swift samples + archive notice — `https://github.com/Supertone-Inc/supertonic`
- Piper voices, `uk/uk_UA/ukrainian_tts/medium` (76.7 MB) — `https://huggingface.co/rhasspy/piper-voices`
- **Piper fine-tuning** — `https://github.com/OHF-Voice/piper1-gpl/blob/main/docs/TRAINING.md`; Ukrainian fine-tune reference, `dmytro-m/uk_UA-serhiy-high` (46 174 training utterances) — `https://huggingface.co/dmytro-m/uk_UA-serhiy-high`; `kontextox/uk_UA-ASMR` dataset — `https://huggingface.co/datasets/kontextox/uk_UA-ASMR`
- sherpa-onnx Swift TTS API — `https://k2-fsa.github.io/sherpa/onnx/swift-api/index.html`, `ios-swiftui/SherpaOnnxTts`; VITS/Piper model config — `offline-tts-vits-model-config`
- **ZONOS3-Mini sizes** (HF API `?blobs=true`, measured 2026-11-20): `backbone-ptq.gguf` 632 MB · `zac.gguf` 2 098 MB · `zac-encoder.gguf` 3 848 MB — `https://huggingface.co/Zyphra/ZONOS3-Mini`
- **Gemma 4 E2B** — `https://huggingface.co/google/gemma-4-E2B-it` (140+ languages, 128K context, E2B/E4B/26B-MoE/31B); GGUF sizes from `https://huggingface.co/lmstudio-community/gemma-4-E2B-it-GGUF` (Q4_K_M 3 269 MB); catalogue card with 5.1 B tag and 4 GB minimum memory — `https://lmstudio.ai/models/google/gemma-4-e2b`
- **Qwen3-1.7B GGUF sizes** — `https://huggingface.co/unsloth/Qwen3-1.7B-GGUF` (UD-IQ4_XS 964 MB, Q4_K_M ~1.1 GB)
- Qwen3 report (119 languages) — `https://arxiv.org/abs/2505.09388`
- Coqui `XTTS-v2` (17 languages, no uk) — `https://huggingface.co/coqui/XTTS-v2`
- Chatterbox language list (23, no uk) — `https://huggingface.co/ResembleAI/chatterbox/discussions/25`
- TranslateGemma (55 languages, `uk` present) — `https://blog.google/innovation-and-ai/technology/developers-tools/translategemma/`
- Apple Translation framework / `LanguageAvailability` — `https://developer.apple.com/videos/play/wwdc2024/10117/`
- `mattt/llama.swift` — `https://github.com/mattt/llama.swift`
- Readium Swift Toolkit (BSD-3), evaluated and deferred — `https://github.com/readium/swift-toolkit`
- FlexNative `swiftui-flx` — `https://swiftui.flexnative.com/llms.txt`
- Design reference — `design/index.html` (Ember Design System 1.0), reconciled in `03-design-spec.md` §9
