<div align="center">
<h1 align="center">EchoMnema</h1>

<p align="center"><b>Your books, read aloud on your iPhone — offline, in English or Ukrainian, translated as it speaks.</b></p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-3DA639?style=flat-square" alt="MIT licence"></a>
  <a href="https://github.com/CrazyChief/EchoMnema/actions/workflows/tests.yml"><img src="https://github.com/CrazyChief/EchoMnema/actions/workflows/tests.yml/badge.svg" alt="Tests"></a>
  <img src="https://img.shields.io/badge/iOS-18%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="iOS 18 or newer">
  <img src="https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 5">
  <img src="https://img.shields.io/badge/on--device-no%20account%20%C2%B7%20no%20telemetry-8957E5?style=flat-square" alt="Runs on device">
  <img src="https://img.shields.io/badge/status-in%20development-ED8B00?style=flat-square" alt="In development">
</p>
</div>

<!-- Hero image once the logo lands (T068 → T069):
<p align="center"><img src="assets/banner.png" alt="EchoMnema" width="70%"></p>
-->

EchoMnema reads your books to you. Import a file, tap a sentence, and the phone starts speaking from that point — the highlight moving with the voice, the way your finger would if you were reading it yourself. It works on a plane, in a tunnel, in a language you do not read.

Ukrainian is why it exists. Most narrators either skip the language or answer with a cloud API that wants your book's text on someone else's server. Here the voice runs on the phone, and so does everything else.

*Mnema* is Greek for memory, *echo* for the voice: a book you keep by hearing it.

## What makes it different

- **The sentence is the unit** of the cursor, the audio chunk, the cache key and the translation. Tap anywhere and playback begins exactly there; the highlight cannot drift a paragraph behind the voice.
- **Translation runs ahead of the voice.** A prefetch window translates roughly a dozen sentences beyond the current one, so the narrator never waits on a translator mid-sentence.
- **Nothing leaves the phone.** No account, no telemetry, no cloud. The only network traffic the app ever makes is downloading a model you asked for.

## What it does

- **Imports EPUB, FB2, PDF and TXT** — four real parsers, each producing addressable sentences rather than paginated layout.
- **Listen like a reader**: gapless narration in English and Ukrainian, tap-to-jump, autoscroll that follows, exact resume at the sentence you stopped on.
- **Translates and speaks the translation** — or shows it beside the original, while the cursor stays with the spoken words.
- **Keeps playing in the background** with lock-screen and headphone controls, so the screen can sleep.
- **Downloads models on demand** from a storage screen, filtered by the RAM your device actually has — a 4 GB phone is never offered a model it cannot hold.
- **Stays honest about what it cannot do** rather than silently degrading (see [what it doesn't do](#what-it-doesnt-do)).

## How it works

```mermaid
flowchart LR
  F[EPUB · FB2 · PDF · TXT] --> S[Sentence store]
  S --> R[Reader]
  S --> T[Translator]
  R --> Q[Narration queue]
  T -->|prefetch, ~12 sentences ahead| Q
  Q --> V[TTS engine]
  V --> O[Audio + highlight]
```

Everything heavy is native C/C++ behind a thin Swift seam: ONNX Runtime and sherpa-onnx for speech, llama.cpp for the promptable translator, Apple's own Translation framework when no prompt is needed.

| Layer | Engine | Weight on disk |
|---|---|---|
| Narration, primary | Supertonic 3 (ONNX; `en` and `uk` of its 31 languages wired up) | 401 MB |
| Narration, fallback | Piper `uk` + `en` voices via sherpa-onnx | 77 + 63 MB |
| Translation, default | Apple Translation framework (iOS 18+) | none, built into iOS |
| Translation, promptable | Qwen3-1.7B IQ4_XS via llama.cpp | ~1.0 GB |
| Translation, quality tier | Gemma 4 E2B Q4_K_M | ~3.4 GB, 8 GB devices only |

## Getting it running

You need an iPhone on iOS 18 or newer, a Mac with Xcode 26, and about ten minutes. A free Apple Account is enough — no paid developer programme.

```sh
git clone <this repository> echomnema && cd echomnema
open EchoMnema.xcodeproj
```

Pick your team in **Signing & Capabilities** (the project ships without one), choose your iPhone, and run. Simulator-only build if you just want to look:

```sh
xcodebuild -scheme EchoMnema \
  -destination 'generic/platform=iOS Simulator' build
```

Then open the app, import a book, and download a voice from the storage screen. On a free account the signature expires after seven days — [SideStore](https://sidestore.io) refreshes it on device, and your library survives re-signing. Sideloading itself is documented in [`docs/08-install-and-refresh.md`](docs/08-install-and-refresh.md).

## Status

A working app, not a release. **63 of 74 roadmap tasks are done**: all four importers, the library, the reader, gapless bilingual narration, translation ahead of the voice, background audio with lock-screen controls, and a RAM-aware model manager. 33,000 lines of Swift, and 290 tests in 49 suites that go green on the simulator in about two and a half minutes and on a GitHub runner for every push.

**Known limitations, with fixes in flight:**

- **Translation stalls on Qwen3-0.6B.** The smallest translator can hang mid-book. Picking Apple Translation or Qwen3-1.7B gets around it.
- **Narration stalls while translation is on.** With any translation engine active, playback can stop mid-sentence and stay stopped; stopping and restarting the narration recovers it.
- **The caret can lag behind the voice, or not appear at all**, when playback starts on a book already in progress. Known-good path: **Continue listening → Open book → Continue from XX%** — narration resumes from there and the highlight follows.
- **English and Ukrainian only**, for narration and translation alike.

Also true today:

- **iOS 17 does not launch.** The project targets 17.0, but Apple's `Translation` framework is `@available(iOS 18.0, *)` and is used unguarded — on a 17.x simulator the app dies before the first frame. Either the target moves to 18.0 or the translation layer gains an availability fallback. Until then, treat 18.0 as the real floor.
- **A UI consistency pass is in progress.** Spacing, borders and type are converging on the design specification; screens may shift.
- **Preset voices only.** Piper fine-tuning was built and lost on Ukrainian quality, so the custom-voice path is deferred rather than shipped weak.
- **Sideload only.** No App Store build, no paid-account features, by design.

## Documentation

The engineering record lives in [`docs/`](docs/) — it is unusually complete, and it is the point as much as the code is.

| Document | What it holds |
|---|---|
| [`docs/00-analysis.md`](docs/00-analysis.md) | Platform and model verification, what was rejected and at what measured cost, the RAM envelope per device class |
| [`docs/01-architecture.md`](docs/01-architecture.md) | Module map, data model, the narration and translation pipelines |
| [`docs/02-features.md`](docs/02-features.md) | 21 features with rules, acceptance criteria and edge cases, traced to tasks |
| [`docs/03-design-spec.md`](docs/03-design-spec.md) | The "Ember" design system: tokens, computed contrast ratios, motion, banned patterns — with [`design/index.html`](design/index.html) as its rendered half |
| [`roadmap/TASKS.md`](roadmap/TASKS.md) | 74 atomic tasks, dependency graph, critical path |

Every claim in those documents is sourced. Model sizes were read from the Hugging Face API rather than estimated; contrast ratios were computed, not eyeballed.

## What it doesn't do

- **DRM.** Unsupported, and it will not be added.
- **OCR for scanned PDFs.** Detected and refused rather than pretended.
- **Voice cloning.** It does not fit an iPhone's memory envelope; the app says so instead of offering a feature that would crash.
- **Sync, accounts, cloud, analytics.** By design. There is no server to sync with.
- **Languages other than English and Ukrainian.** Narration and translation both run `en` and `uk` only — the engine can speak more, but two voices are what is wired, tested and shipped.

## Supporting the project

EchoMnema is one person's work. No company, no ads, no subscription, no upsell — the models come from Hugging Face, so there is no hosting bill to pay. What support actually buys is time, and occasionally a device to test on.

If the app earns a place on your phone, you can buy me a coffee. If you would rather not, nothing changes: the app is identical either way, and it stays MIT.

<p align="center">
  <a href="https://www.buymeacoffee.com/crazychiefv" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me a Coffee" style="height: 60px !important;width: 217px !important;" ></a>
</p>

## Licence

Code, specification and roadmap are **MIT** — see [`LICENSE`](LICENSE). The name, logo and app icon are not part of that grant, and the models keep their own licences (OpenRAIL-M, Apache-2.0, Gemma Terms), recorded per entry in [`EchoMnema/Resources/models.json`](EchoMnema/Resources/models.json). Bundled third-party components and their texts are listed in [`docs/third-party-notices.md`](docs/third-party-notices.md).

Issues and pull requests are welcome. There is no CLA and no contributor agreement — contributions land under the same MIT terms.
