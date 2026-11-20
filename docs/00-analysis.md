# 00 — Analysis: on-device multilingual audiobook reader for iOS

**Project:** `book_reader` — personal iOS app: import books, read them aloud with TTS, translate on the fly, clone a voice.
**Date:** 2026-11-20
**Target:** iPhone, personal install (free Apple Account + sideload), single user = owner.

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

Nothing in the brief is optional. R2/R6 is the only requirement with no clean off-the-shelf answer — see §4.1.

---

## 2. Platform reality check (verified, not assumed)

Facts below were read from primary sources during this analysis. Anything unverified is labelled **UNVERIFIED** and must be proven in a task before it is depended on.

### 2.1 Sideloading a personal app without a paid account

| Fact | Source |
|---|---|
| Provisioning profile from a free ("Personal Team") account **expires 7 days** after issuance; rebuild + reinstall required | Apple — *About your developer account* (`developer.apple.com/help/account/basics/about-your-developer-account`) |
| Max **3 apps** signed at once; roughly **10 new App IDs per rolling week** | Apple developer docs, corroborated by `builds.io` guide (2026) |
| iOS 16+ requires **Developer Mode** enabled on device before a development-signed build installs | `betadrop.app` free-account summary |
| **SideStore** (AltStore fork) refreshes signatures on-device through a local VPN — no computer needed after one-time pairing | `builds.io` sideload guide; r/sideloaded guides |
| AltStore auto-refresh needs AltServer running on a machine on the same network | `techybuff.com` / `inforiver.org` guides |
| Push notifications, Sign in with Apple, TestFlight are unavailable on a free account | Apple docs (as supplied by owner) |

**Consequences for this app:** no push, no background server, no App Store. Background *audio* playback is a normal iOS capability (`UIBackgroundModes: audio`) and does work under free provisioning. The 7-day refresh is the only operational tax — mitigated by SideStore (§6, D6). App data survives a refresh; if the profile is allowed to lapse the app simply will not launch until re-signed.

### 2.2 TTS on-device, English + Ukrainian (R17)

| Candidate | Ukrainian? | Voice cloning? | Runtime / iOS path | Verdict |
|---|---|---|---|---|
| **Supertonic 3** (Supertone, 99M) | **Yes** — `uk` in the 31-language list (`en, bg, cs, da, de, el, es, et, fi, fr, hi, hr, hu, id, it, ko, ja, lt, lv, nl, pl, pt, ro, ru, sk, sl, sv, tr, **uk**, vi, ar`) | **No** — preset voice *styles* (10 voices, "263 voices across scenes/emotions" in the demo) | ONNX Runtime; repo ships **official `ios/` and `swift/` sample folders** | **Primary engine.** Best quality-per-compute for uk |
| **Piper VITS** `uk_UA-ukrainian_tts-medium` | **Yes** (3 speakers) | No (fine-tune possible offline) | 76.7 MB `.onnx` + `tokens.txt`; **sherpa-onnx has a Swift TTS API and iOS SwiftUI demo** | **Fallback / low-memory engine** |
| **ZONOS3-Mini** (Zyphra, 100M active / 800M total) | **Yes** — Ukrainian listed in its 43 languages | **Yes** — zero-shot from a reference clip | **Native C++/GGML runtime released**, plus WebGPU; Apache-2.0 weights, MIT code | **Only viable cloning path** — Phase 6 spike |
| Coqui **XTTS-v2** | **No** — 17 languages, uk absent | Yes | — | **Rejected** (kills the obvious choice) |
| **Chatterbox** Multilingual | **No** — 23 languages, uk absent | Yes | — | **Rejected**; also archived Aug 2026 |
| **Kokoro-82M** | **No** — 8 languages | No | — | **Rejected** |
| Apple `AVSpeechSynthesizer` | uk voice presence **UNVERIFIED** on iOS 26 | No | Zero cost | Keep as a **dev stub only**; do not ship as the voice engine |

Note on Supertonic 3: the GitHub repo was **archived 2026-09-09** (read-only, no fixes). Weights are OpenRAIL-M, sample code MIT. Frozen is acceptable for a personal reader — the trade is "no future fixes" for "smallest, highest-quality uk-capable ONNX model with a working iOS sample". Piper stays wired as the escape hatch.

### 2.3 Translation on-device, promptable, small (R18)

| Candidate | uk coverage | Promptable? | Footprint | Role |
|---|---|---|---|---|
| **Qwen3-1.7B** (GGUF Q4_K_M) | Yes — Qwen3 covers **119 languages/dialects**, "strong multilingual instruction following and translation" (Qwen3 report, arXiv 2505.09388) | **Yes** — it is an instruct LLM, so a free-form context prompt works natively | ≈1.0–1.2 GB | **Primary context-aware translator** |
| **Qwen3-0.6B** | Same family | Yes | ≈0.4 GB | Low-memory tier (≤6 GB devices) |
| **TranslateGemma 4B** (Gemma 3 based) | **Yes** — `uk` present in the 55-language set | Purpose-built MT; instruction channel narrower | ≈2.5–3 GB Q4 | Optional **quality tier**; too heavy as default |
| **Apple Translation framework** (iOS 18+) | Ukrainian added to Apple Translate 2023; the framework exposes `LanguageAvailability.supportedLanguages` — **probe at runtime, do not assume** | **No** — fixed translation session, no custom prompt | 0 (system models, per-pair download) | **Default fast path** for plain translation |
| Opus-MT `en-uk` (Marian) | Yes | No | ≈300 MB | Rejected — no prompting, worse fluency than Qwen3 at similar cost |

Decision: **three tiers behind one protocol** (F11). Apple = instant/plain, Qwen3-1.7B = context-aware, TranslateGemma 4B = opt-in quality. That satisfies "small and reliable enough" and "supports extra prompting" without betting the app on one runtime.

### 2.4 Document parsing

| Format | Chosen approach | Why |
|---|---|---|
| EPUB | `ZIPFoundation` → `container.xml` → OPF → spine → XHTML → text | We need **plain text with stable sentence IDs**, not paginated layout. Readium Swift Toolkit (BSD-3) is excellent but is a rendering/publication toolkit; it would add a large dependency we do not consume. Revisit only if fidelity rendering is needed. |
| FB2 | `XMLParser` over `<body>`/`<section>`, strip `<binary>` images | FB2 is XML; often **windows-1251** — encoding detection is mandatory |
| PDF | `PDFKit` `PDFPage.string` | Free; detect zero-text pages → **scanned PDF**, refuse with a clear message (OCR is out of scope) |
| TXT | Encoding sniff (BOM → UTF-8 → CP1251 → UTF-16) | Ukrainian books are frequently CP1251 |

### 2.5 Runtimes / dependencies

| Need | Choice | Note |
|---|---|---|
| ONNX inference (Supertonic, Piper) | ONNX Runtime Mobile (C/C++ → XCFramework) | sherpa-onnx is the shortcut: it wraps ONNX Runtime **and** VITS/Piper TTS with a Swift API and ships an iOS SwiftUI TTS sample |
| Small LLM (Qwen3 GGUF) | `llama.cpp` via `mattt/llama.swift` (SPM, prebuilt XCFramework) **or** MLX-Swift | llama.swift follows upstream releases via SPM versioning — lowest integration cost |
| ZIP / XML | ZIPFoundation, Foundation `XMLParser` | No third-party XML layer needed |
| Persistence | SwiftData (iOS 17+) | Books/chapters/tags/progress; caches as files keyed by content hash |
| UI | SwiftUI + FlexNative `swiftui-flx` components | See `03-design-spec.md` |

MLX note: MLX-Swift works on device but **not in the simulator** (no GPU emulation) — all LLM work is tested on hardware.

---

## 3. Architecture decision records

**D1 — Native SwiftUI, not Flutter/React Native.** *(owner sign-off requested)*
Every hard part of this app is a C/C++ runtime: ONNX TTS, llama.cpp. In Flutter/RN each becomes a platform channel plus a duplicated Swift layer, and background audio + Now Playing still land in Swift. Native also keeps the FlexNative component library applicable (R16). Cost: iOS-only — acceptable, the owner has an iPhone and no second platform requirement.
*Rejected:* Flutter (faster UI, double the ML integration), RN (weakest audio story).

**D2 — Sentence is the unit of work.** Cursor, highlight, TTS chunk, translation unit and cache key are all the **sentence**. Paragraph-level chunks make the cursor coarse (a paragraph can be 30 s of audio); word-level makes the LLM and TTS scheduler chatty. Sentence granularity is what makes R13 ("cursor moves") feel correct.

**D3 — Translation is a prefetch pipeline, not an on-demand call.** A reader consumes text at speaking speed; translation must stay *ahead* of the voice. A lookahead worker keeps N sentences translated beyond the cursor; below a low-water mark it blocks playback rather than stalling mid-sentence.

**D4 — Models are data, not bundled resources.** Every TTS/LLM model is a downloadable asset with URL, byte size, SHA-256, license text and RAM class, described in a manifest (F8). The app never assumes a model exists; it prompts, downloads, verifies, then activates. This is what makes R5 real.

**D5 — Storage split.** SwiftData for structured state; file system for book source, extracted text, generated audio, and model weights. Everything cached is purgeable and re-derivable.

**D6 — Distribute via SideStore; AltStore is the fallback.** SideStore refreshes the 7-day signature on-device. Setup cost paid once.

---

## 4. Risk register

| ID | Risk | Severity | Mitigation |
|---|---|---|---|
| **RK1** | **Voice cloning in Ukrainian on-device is the one genuinely unsolved requirement.** XTTS/ Chatterbox/ Kokoro have no `uk`. ZONOS3-Mini is the only candidate (Apache-2.0, uk, GGML runtime) but has **not** been proven to build and run in an iOS app | **High** | Timeboxed spike (T047) with a hard gate: *one sentence of uk narration from a 15 s reference clip on device*. Fail → ship preset voices, keep cloning in "v2". Never block P0–P5 on it |
| RK2 | Memory: Qwen3-1.7B (~1.1 GB) + TTS + audio buffers on a 6 GB iPhone | High | RAM-class tiers (0.6B vs 1.7B), `didReceiveMemoryWarning` unload, translation and TTS never both hot for long; measured in T053 |
| RK3 | Supertonic 3 is archived (no fixes/security patches) | Medium | Pin exact revision; Piper fallback engine already implemented (T033); model manifest allows swapping engines without app change |
| RK4 | 7-day profile expiry interrupts a long book | Medium | SideStore refresh; progress + position persisted every sentence; note in ops doc that a lapsed profile blocks launch until re-signed |
| RK5 | On-the-fly translation slower than speaking rate | Medium | Lookahead ≥ 60 s of audio; per-book "translate ahead" worker starts before play; Apple tier as instant fallback |
| RK6 | Scanned PDFs yield no text | Low | Explicit detection + user-facing refusal, not silent empty chapter |
| RK7 | **Language-pair mismatch:** translation supports 55–119 languages, TTS supports 31 | Medium | Target language picker lists only the **intersection** with the active TTS model's voices |
| RK8 | CP1251/Cp866 TXT & FB2 mojibake | Low | Encoding sniff + manual override in metadata editor |

---

## 5. Assumptions (flag if wrong)

1. Books are DRM-free. No DRM support, no circumvention.
2. Personal, single-user install. No accounts, no sync, no sharing, no analytics.
3. Reading is English → Ukrainian (or English → English) primarily; the architecture keeps source/target configurable per book.
4. One device family: iPhone (iPad layout is a bonus, not a requirement).
5. Voice cloning is for the owner's own voice — reference audio of himself.

---

## 6. Decisions the owner must make (3, with recommendations)

| # | Question | Recommendation |
|---|---|---|
| **Q1** | TTS engine of record: Supertonic 3 (better quality, uk, official iOS sample, but archived) vs Piper (duller, 77 MB, actively maintained runtime)? | **Supertonic 3 primary, Piper wired as fallback.** Both land in P4 anyway; the manifest makes it a data change |
| **Q2** | Voice cloning: keep it as a timeboxed Phase 6 spike with a "preset voices only" fallback, or cut it to v2 now? | **Keep the spike.** It is the only genuinely interesting risk in the project, and it is isolated from the rest by the `TTSEngine` protocol |
| **Q3** | Default translation engine: Apple framework (instant, zero download, no custom prompt) or Qwen3-1.7B (context-aware prompt, ~1.1 GB, slower)? | **Apple by default, Qwen3 per-book override**, plus a quality bake-off task (T046) that decides with numbers |

If Q1–Q3 stay unanswered, implementation proceeds on the recommendations above — no task is blocked by them.

---

## 7. Sources

- Apple, *About your developer account* — `https://developer.apple.com/help/account/basics/about-your-developer-account`
- Supertone, `Supertone/supertonic-3` model card (31 languages incl. `uk`, OpenRAIL-M weights) — `https://huggingface.co/Supertone/supertonic-3`; iOS/Swift samples + archive notice — `https://github.com/Supertone-Inc/supertonic`
- Piper voices, `uk/uk_UA/ukrainian_tts/medium` (76.7 MB) — `https://huggingface.co/rhasspy/piper-voices`
- sherpa-onnx Swift TTS API — `https://k2-fsa.github.io/sherpa/onnx/swift-api/index.html`, `ios-swiftui/SherpaOnnxTts`
- Zyphra, *ZONOS3-Mini* (Apache-2.0, 43 languages incl. Ukrainian, C++/GGML + WebGPU runtimes) — `https://huggingface.co/blog/Zyphra/zonos3-mini`, `https://github.com/Zyphra/ZONOS3-Mini`
- Coqui `XTTS-v2` model card (17 languages, no uk) — `https://huggingface.co/coqui/XTTS-v2`
- Chatterbox language list (23, no uk) — `https://huggingface.co/ResembleAI/chatterbox/discussions/25`
- Qwen3 report (119 languages, multilingual instruction following) — `https://arxiv.org/abs/2505.09388`
- TranslateGemma (55 languages, `uk` present) — `https://blog.google/innovation-and-ai/technology/developers-tools/translategemma/`
- Apple Translation framework / `LanguageAvailability` — `https://developer.apple.com/videos/play/wwdc2024/10117/`
- `mattt/llama.swift` (llama.cpp XCFramework via SPM) — `https://github.com/mattt/llama.swift`
- Readium Swift Toolkit (BSD-3), evaluated and deferred — `https://github.com/readium/swift-toolkit`
- FlexNative `swiftui-flx` — `https://swiftui.flexnative.com/llms.txt`
