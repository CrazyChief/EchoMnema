# 11 — ZONOS3-Mini: can we ship it, and what does it cost?

**Status:** investigation complete, awaiting decision · **Date:** 2026-11-27
**Question:** we excluded ZONOS3-Mini TTS from delivery. Reconsider it.
**Evidence:** Hugging Face API tree + card, `Zyphra/ZONOS3-Mini` git tree and the runtime's own docs (`servers/ggml/README.md`, `docs/INTERNALS.md`), commit `2921b88`, 2026-11-17. Every size below is a byte count from the API, not an estimate.

---

## 1. The four answers

| Question | Answer |
|---|---|
| **Can it run on iOS with Swift?** | Yes, but not with a Swift runtime. The model ships a C++/ggml inference engine with a **Metal** backend. iOS path = cross-compile that engine (ggml + Metal + their patch set) into an `.a`/`.xcframework`, call it from Swift through **Objective-C++**. No Swift TTS implementation exists, and CoreML is not a realistic route (§5). |
| **Will it fit on a mobile device?** | Yes, on a 6 GB device. Runtime weights are **1.12 GB**, state is ~2.5 MB and does **not grow with audio length**, peak footprint lands ~1.2–1.5 GB above baseline. The real constraint is **co-residency with our translation LLM** (§4.4). |
| **Do we need all 30.9 GB?** | **No — 1.16 GB, 3.8 % of the repo.** The other 29.7 GB is PyTorch training checkpoints (15.3 GB), browser builds (5.7 GB), a full-size decoder we don't need (2.2 GB) and an audio encoder + SSL teacher (5.6 GB) used only for raw-reference cloning. §3 has the table. |
| **How is it possible on iOS at all?** | Because it is not a diffusion TTS or a big transformer. It is a **15 Hz token model** over a 800 M MoE backbone with 100 M active parameters, so a forward pass reads ~80 MB of quantized weights; at 15 frames/s that is ~1.2 GB/s — a few percent of an A15's memory bandwidth. The heavy lifting is small matrices at low frequency, which is exactly the workload `ggml`+Metal is built for. |

**Verdict:** technically ship-able, and better aligned with our needs than the current narrator on three counts — 44.1 kHz output, 43 languages including Ukrainian, and **Apache-2.0** weights against Supertonic's OpenRAIL-M. It is not a drop-in: we would own an iOS port that upstream does not have. Cost is a build pipeline plus an Objective-C++ shim; risk is concentrated in one place (§9).

---

## 2. What the model actually is

Verified from `servers/ggml/README.md` and `docs/INTERNALS.md`, not inferred:

- **Backbone `lm/zonos3_mini`**: 11 layers, width 1024, **800 M total / ~100 M active** parameters per token — latent MoE, 64 experts, top-2 routing from layer 1. **9 of 11 layers are Gated DeltaNet**, 2 are global attention, with Full AttnRes (no additive residual stream).
- **Output**: ten codebooks × 4096 entries at **15 Hz**, emitted under a delay pattern — **one forward pass predicts all ten codebooks of the next frame**, so the backbone runs at 15 Hz, not 150.
- **Codec**: ZAC1 dual-encoding, hop 2940 samples, **44.1 kHz mono** out through a multi-resolution iSTFT head. `keep2_plain` is a pruned 2-layers-per-stage decoder, ~3× faster than `full_mr`.
- **Text**: SuperBPE-8192 tokenizer **embedded in the backbone GGUF**; NeMo text normalisation for en/zh/ja/ko/de/es/fr/it/pt via a Rust library; **Ukrainian has no NeMo path — it passes through as written**, which makes our own `uk` number-word stage (T057) load-bearing rather than optional.
- **Conditioning**: prompt = 1 speaker row + 3 condition rows (loudness, `fmax`, speaking rate, each a bucket class) + text + silence prefill. Speaker identity comes from either a **192-d MECT-B2 speaker embedding** (45 MB encoder) or raw reference codes. Saved embeddings/codes need **no encoder at inference**.
- **Streaming**: prefix decode windows ramp 1 → 2 → 4 → 8 → 15 frames; with `stream_codebooks=1` the first audio arrives after **one** generated row instead of ten.
- **Context**: 32 k rows; 15 Hz → 10 minutes of audio is 9000 rows.

Two consequences that shape everything else: state is **constant-size** (each GDN layer keeps one FP32 `[4,128,128]` recurrent matrix plus a `[1536,3]` conv history — 2.4 MB for all nine layers), and compute is **memory-bandwidth-bound, not FLOP-bound**.

---

## 3. The 30.9 GB question

Repo total: **342 files, 30.92 GB**. What each part is, and whether we need it:

| Part | Size | Needed? | Why |
|---|---|---|---|
| `gguf/backbone-ptq.gguf` | 663.15 MB | **Yes** | Q4_0 experts / Q8_0 mixers backbone; embeds tokenizer, condition edges, silence frame |
| `gguf/zac-keep2.gguf` | 452.33 MB | **Yes** | Default waveform decoder; needed for any audio at all |
| `gguf/spk-encoder.gguf` | 45.39 MB | **Yes** | Speaker embeddings — the only cloning path that does not need the 4 GB encoder |
| `gguf/voices/*` | 21.56 MB (82 files) | Recommended | 27 shipped voices as clip + `.codes.npy` + `.embedding.npy`; **zero encoder needed** |
| `gguf/steer.gguf` | 0.20 MB | Optional | Voice design / emotion / accent directions |
| `gguf/zac.gguf` | 2.20 GB | No | Full-size `full_mr` decoder — better, 4.9× the size |
| `gguf/zac-encoder.gguf` + `ssl-teacher.gguf` | 5.58 GB | No | Raw-reference cloning from an arbitrary clip. Not needed with embeddings or precomputed codes |
| `gguf/backbone-ptq-edit.gguf` + `gguf/edit/` | 0.92 GB | No | Speech editing |
| `lm/`, `autoencoder/`, `speaker_encoders/` | 15.34 GB | No | PyTorch training checkpoints — conversion inputs only |
| `web/` | 5.69 GB | No | WebGPU browser builds (but see §5.4 — 966 MB of it is a useful phone-tuned reference) |
| `assets/`, `registries/`, `tools/` | 0.01 GB | No | Repo bookkeeping; registries are already embedded in the backbone |

**Minimum: 1.183 GB with all 27 voices, 1.161 GB with one.** `hf download` needs one call per file — our `models.json` already models exactly that (`files[]` with per-file `url`, `bytes`, `sha256`), and HF's `paths-info` endpoint returns the LFS `sha256` for each file, e.g. `backbone-ptq.gguf` → `66fceb6d…4ceec`. Pin `version` to repo commit `2921b88`.

Two things worth stating plainly:

- `gguf/` as a folder is 9.89 GB. Anyone told "download the GGUF" wastes 8.7 GB. Only three files are needed.
- The 663 MB backbone is **already the quantized model**. There is no 2.6 GB fp16 version to shrink later — `backbone-f16.gguf` is for parity testing only, and the repo's own qualification shows PTQ is not a quality cliff (seed-1 ASR WER 16.7 % PTQ vs 16.7 % F16; over three seeds 11.1 % vs 22.2 %; one prompt aside, 0.0 % vs 6.7 %).

---

## 4. Does it fit a phone

### 4.1 Storage

1.18 GB download, 1.18 GB on disk, next to Supertonic (401 MB), qwen3-1.7b (1.01 GB) and a 500 MB audio cache. `ramClass 6` row, same class as every existing TTS entry.

### 4.2 Compute

Backbone per forward: ~100 M active params × ~0.83 B/param (mixed Q4_0/Q8_0) ≈ **83 MB read**, 15×/s ≈ **1.25 GB/s**. A15/A16-class bandwidth is 34–51 GB/s, so the backbone wants ~3 % of it. FLOPs are ~3 GFLOP/s. The decoder adds a 452 MB model evaluated over ≤15-frame windows, 15×/s.

This is the same order of work as `whisper.cpp` on an iPhone, which is a solved problem — and Zyphra's own card claims real-time on phones *in a browser*, which is the same GPU class with less headroom. **Do not ship on that claim alone**: it is our single most important measurement (§7).

### 4.3 Memory

| Item | Size | Grows with length? |
|---|---|---|
| Backbone (mmap'd, file-backed → reclaimable) | 663 MB | no |
| keep2 decoder | 452 MB | no |
| spk-encoder (only while embedding a clip) | 45 MB | no |
| GDN recurrent state, 9 layers × FP32 [4,128,128] | 2.4 MB | **no** — constant |
| Conv history, 9 × [1536,3] | 0.17 MB | no |
| Global-attention KV, 2 layers, at 9000 rows | ~9 MB | yes, linearly, and small |
| Decoder window (≤15 frames × 2940 samples) | < 1 MB | no |

Peak ≈ **1.2–1.5 GB** above baseline on a 6 GB device. That is the good news, and it is unusual: a transformer at 15 Hz for ten minutes would need a real KV cache; GDN does not.

### 4.4 The actual risk: who else is in memory

Our narration pipeline **translates ahead while narrating** (F11/F12, T058's 12-sentence lookahead). Zonos (1.18 GB) + `qwen3-1.7b-iq4xs` (1.01 GB) + Supertonic if still loaded (0.40 GB) + app ≈ **2.6–3.0 GB resident**. Foreground jetsam limits on 6 GB iPhones sit in that neighbourhood. T053 added memory-warning unloads, but a warning is not a budget.

Mitigations, in order of preference: (a) unload the Zonos model when only translation is active and vice versa, (b) fall back to `qwen3-0.6b` (397 MB) while Zonos is resident, (c) serialize — pause translation prefetch during synthesis. This is a policy decision inside the app, not a model limitation, but it must be decided before shipping, not after a crash report.

---

## 5. How to run it on iOS

Five routes were considered. Only the first is recommended.

### 5.1 Chosen: cross-compile their ggml engine, call it from Objective-C++

`servers/ggml` is a C++23 program over a vendored `ggml` submodule (`ggml-org/ggml`, the library behind llama.cpp/whisper.cpp) with five Metal patches applied at configure time: `metal-conv1d-implicit`, `metal-encoder-throughput`, `metal-fusion-exact`, `metal-ncb-env`, `metal-rope-back-template`. Their public header `src/zonos3.h` exposes exactly what we need — `zonos3_model_load(…, use_gpu)`, `zonos3_build_prompt`, `zonos3_batch_*`, `zonos3_generate` — and is **C++ (no `extern "C"`)**, so Swift needs an Objective-C++ shim. Our project already has that seam: `EchoMnema-Bridging-Header.h` imports ONNX Runtime's C API and the target already links `-lc++`.

Work inventory:

1. Build pipeline: CMake with an iOS toolchain file, `GGML_METAL=ON`, `GGML_ACCELERATE=ON`, arm64 device + arm64 simulator, patches applied; package `libzonos3.a` + `libggml*.a` as an `xcframework` in `Vendor/` — the same shape as `Vendor/onnxruntime.xcframework`.
2. **Rust dependency**: text normalisation is `third_party/zyphra-textnorm` (MIT), built with cargo by CMake. For iOS we cross-compile it once (`rustup target add aarch64-apple-ios`) and link the static lib. Not doing this leaves English numbers read as digit strings.
3. Exclusions: `server/`, `main.cpp`, `app.cpp`, `pyhost/workers`, `edit`, `quantize/prune/perplexity`, `ssl-encoder`, `zac-encoder`. Needed sources are the `zonos3-*.cpp` family plus `zac.cpp`, `spk-encoder.cpp`, `wav.cpp`.
4. Language standard: the project builds `gnu++17` today; their header and sources need **C++23**. Raise `CLANG_CXX_LANGUAGE_STANDARD` on the app target (harmless for existing ObjC/C) or keep their code entirely behind the prebuilt lib and a C-only header.
5. Shim + adapter: `Zonos3.mm` (C API: load / voices / synthesise-streaming / unload) and `Zonos3Engine: TTSEngine` in Swift.
6. Simulator caveat: ggml's Metal backend does not run usefully on the iOS Simulator, so engine numerics must be verified on device; simulator tests cover plumbing only.

### 5.2 Rejected: WebGPU in a `WKWebView`
They already run in browsers, and `web/` holds a 966 MB phone-tuned build (`backbone` 675 + `zac` 246 + `spk` 45). But: no offline model management, no background audio, awkward state passing, poor thermals, and a second implementation of our playback path. A demo path, never a product path.

### 5.3 Rejected: MLX Swift
Their MLX server targets Apple-silicon macOS. MLX Swift supports iOS Metal, but Gated DeltaNet, top-2/64 MoE routing and the iSTFT head would each need custom kernels — strictly more work than compiling an existing, numerically-verified implementation.

### 5.4 Rejected: CoreML / ANE
Dynamic expert routing, a custom recurrent layer and a multi-resolution iSTFT head are all poor ANE citizens. This is a research project, not a port.

### 5.5 Rejected: Zyphra's hosted API
Trivial to integrate, contradicts the product's on-device promise; useful only as a quality reference during the bake-off.

---

## 6. What it changes in our code

Concrete deltas, each verified against the source:

| # | Delta | Evidence | Change |
|---|---|---|---|
| 1 | **Sample rate.** Our pipeline is 24 kHz end to end; Zonos emits 44.1 kHz | `TTSEngine.swift:26`, `AudioGraph.swift:69`, `AudioCache.swift:138` and the 24 kHz assert at `AudioCache.swift:166` | v1: resample 44.1 → 24 kHz in the adapter (vDSP, ~free). Later: per-engine rate (FI), which touches the cache header and the graph |
| 2 | **Model manifest.** New `tts` row, 5+ files, `ramClass 6` | `models.json`, `ModelEntry.files[]`, `ModelRegistry.swift:107` gating | Add `zonos3-mini`, `version` = repo commit, per-file sha256 from `paths-info` |
| 3 | **Cache.** Key already includes `engineID` | `AudioCache.swift:35` | No change; switching engines stays safe |
| 4 | **Granularity.** We synthesise per sentence with 2-sentence prefetch | `SynthesisQueue.swift` | v1 sentence-level. Zonos supports 10-minute generations and streaming, so paragraph-level is possible — but it breaks per-sentence highlight/cursor unless we take timings from `zonos3_locate_text_span` |
| 5 | **Determinism.** Sampling is temperature 0.75 / top-k 80 / top-p 0.69 with a repetition penalty over the last 96 frames | `INTERNALS.md` §91 | Voice timbre must be pinned per book (fixed seed + fixed speaker embedding), otherwise sentence-to-sentence timbre drifts |
| 6 | **Text prep.** Ukrainian has no NeMo normaliser | `README.md` | T056 (de-hyphenation) and T057 (uk numbers) become prerequisites for good `uk` output, not polish |
| 7 | **Engine seam.** `TTSEngine` protocol is engine-agnostic | `TTSEngine.swift:30-50` | Zonos is a third `.tts` implementation; `TTSEngineLoader` fallback keeps Piper as the safety net |

Nothing in our architecture blocks this. The seam that matters — `TTSEngine`, `ModelRegistry`, `AudioCache` — was designed for exactly this.

---

## 7. What must be measured before we commit

Ordered by how much they could change the decision:

1. **Real-time factor on the target iPhone** (A15-class, 6 GB) — backbone + keep2 decoder, streaming a 30-sentence chapter. Gate: RTF ≤ 0.5 with the UI responsive. *Unknown: no published iOS number.*
2. **Jetsam behaviour with the translation LLM resident** (§4.4). Gate: one hour of narration + lookahead translation, no memory kill.
3. **Quality on our own corpus** — Ukrainian literary prose and English technical text, ASR WER plus listening, against Supertonic 3 and Piper. Zyphra's own PTQ qualification includes a known pathology (a speaker-less CLI path renders one eval prompt as an unrelated sentence on *every* backbone), so quality must be judged on our text, not their table.
4. **Cross-sentence prosody.** Per-sentence synthesis resets prosody at every full stop. Listen for audibly clipped sentence endings before deciding granularity.
5. **First-launch cost** — shader compilation and weight page-in; a 663 MB mmap'd file is first-touch slow.
6. **Thermals and battery** over a 30-minute session.
7. **Build reproducibility** — the `.xcframework` must rebuild from a script on a clean machine, including the Rust target and the five Metal patches.

---

## 8. Licensing

| Component | Licence | Consequence |
|---|---|---|
| Weights (`Zyphra/ZONOS3-Mini`) | **Apache-2.0** (card metadata; no `LICENSE` file in the weights repo) | Commercial distribution allowed with notice. **Better than Supertonic's OpenRAIL-M**, which is the current narrator's licence |
| Inference engine (`Zyphra/ZONOS3-Mini`) | MIT | Include notice |
| `zyphra-textnorm` | MIT | Include notice |
| `ggml` | MIT (upstream) | Include notice |

Shipping the weights inside the app is permitted. I would still make it a **download**, not a bundle: it keeps the IPA small and lets a 4 GB device never see it.

---

## 9. Risks, honestly stated

1. **We would be the first iOS build.** Upstream has no iOS target, no Android target, no Swift bindings (verified: the only Apple artefacts are touch icons and a macOS `.app`). Precedent for the *stack* is strong; precedent for *this repo on iOS* is zero. Budget for the build pipeline being the long pole.
2. **C++23 + Rust on a mobile toolchain.** Both are solvable in a day each, but they are the two places where "it built on the Mac" stops being evidence.
3. **Metal patch set.** Five patches carry Metal correctness and speed. Skipping them is not an option, so our build must run their configure path rather than a hand-rolled file list.
4. **`keep2` vs `full_mr`.** We start with the 452 MB pruned decoder; the 2.2 GB full decoder is a quality lever we are choosing not to pull (FI candidate).
5. **No word-level timings** in the default API. Sentence highlighting survives; word highlighting would need `zonos3_locate_text_span` / span-follow work.
6. **Voice cloning changes the product.** With `spk-encoder` (45 MB) we get 60-second-reference cloning on device and no fine-tuning — which would **supersede FI-05** (custom voice via fine-tune) and make the abandoned 047–050 voice chain unnecessary. That is an upside, but it is a separate decision.

---

## 10. Recommendation

**Yes — as an opt-in, downloadable third narration engine behind a measured gate, not as a Supertonic replacement and not bundled.**

Ship order (proposed tasks, 070–074; no task file is created until this document is approved):

| # | Task | Depends on | Gate it clears |
|---|---|---|---|
| 070 | **Build pipeline** — cross-compiled `zonos3.xcframework` (ggml+Metal+patches, Rust textnorm, arm64 device/sim), reproducible script under `Scripts/`, vendored like `onnxruntime.xcframework` | — | §7.7 |
| 071 | **Engine + shim** — Objective-C++ C API, `Zonos3Engine: TTSEngine`, 44.1→24 kHz resample, streaming into the existing queue | 070 | §7.1 |
| 072 | **Model row + voices** — `zonos3-mini` manifest entry (1.18 GB, `ramClass 6`, per-file sha256), default voice pack, per-book seed/embedding pinning | 070 | §6.2, §6.5 |
| 073 | **Quality bake-off** — uk + en corpus, ASR WER and listening vs Supertonic 3 / Piper, written verdict | 071, 072 | §7.3, §7.4 — **go/no-go on becoming the default engine** |
| 074 | **Memory & thermal policy** — co-residency with the translation LLM, unload ordering, one-hour soak | 071, 073 | §7.2, §7.6 |

Sequenced after them, only if 073 passes: paragraph-level chunking with span-follow timings, `full_mr` decoder, zero-shot custom voice (supersedes FI-05).

**Kill criteria** — stop and revert to Supertonic if any holds: RTF > 1.0 on the target device, jetsam kills inside one hour of normal narration, or 073 shows no quality gain over Supertonic on Ukrainian.

**Future-improvement entries to log on approval:** FI-10 native 44.1 kHz pipeline (no 24 kHz downsample), FI-11 `full_mr` decoder as a quality tier, FI-12 raw-reference cloning (`zac-encoder` + `ssl-teacher`, 5.6 GB), and a supersession line under FI-05.

---

## 11. Evidence index

| Claim | Source |
|---|---|
| 30.92 GB / 342 files, per-file sizes | `GET /api/models/Zyphra/ZONOS3-Mini/tree/main?recursive=true` |
| Per-file sha256 | `POST /api/models/Zyphra/ZONOS3-Mini/paths-info/main` |
| Apache-2.0 weights | model card metadata |
| 800.5 M total / 100 M active, 15 Hz, 10 codebooks, GDN hybrid | `servers/ggml/README.md`, `docs/INTERNALS.md` |
| Minimal file set + `keep2` pruned decoder | `servers/ggml/README.md` §Prepare models |
| GDN state shape, constant memory | `docs/INTERNALS.md` §73 |
| Streaming windows, first-audio after 1 row | `docs/INTERNALS.md` §267 |
| PTQ vs F16 quality | `docs/INTERNALS.md` §253 |
| No iOS/Swift target | GitHub tree of `Zyphra/ZONOS3-Mini` |
| Metal patch set | `servers/ggml/patches/` |
| C++ API, no `extern "C"` | `servers/ggml/src/zonos3.h` |
| 24 kHz pipeline assumptions | `TTSEngine.swift:26`, `AudioGraph.swift:69`, `AudioCache.swift:138,166` |
| Manifest shape | `EchoMnema/Resources/models.json`, `ModelRegistry.swift:107` |
