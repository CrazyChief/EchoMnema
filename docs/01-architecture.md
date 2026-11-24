# 01 — Architecture

## 1. Shape of the app

```
┌──────────────────────────────────────────────────────────────────┐
│ Presentation (SwiftUI, MainActor)                                │
│  LibraryView · ReaderView · PlayerBar/NowPlaying · ModelsView     │
│  FiltersSheet · VoiceStudioSheet · SettingsView                   │
└───────────────▲──────────────────────────────────────────────────┘
                │ @Observable view models
┌───────────────┴──────────────────────────────────────────────────┐
│ Domain                                                           │
│  PlaybackCoordinator (MainActor) — owns the CURSOR               │
│  NarrationPipeline — sentence queue = f(cursor, mode)            │
│  TranslationPrefetcher — keeps a translated window ahead         │
└───┬─────────────┬──────────────┬──────────────┬──────────────────┘
    │             │              │              │
┌───▼──────┐ ┌────▼─────┐ ┌──────▼──────┐ ┌─────▼──────────┐
│ Ingestion│ │ TTS      │ │ Translation │ │ Library store  │
│ actor    │ │ actor    │ │ actor       │ │ (SwiftData)    │
│ epub/txt │ │ Supertonic│ │ Apple /     │ │ books, tags,   │
│ pdf/fb2  │ │ Piper +  │ │ Qwen3 /     │ │ progress,      │
│          │ │ custom V │ │ quality tier│ models         │
└───┬──────┘ └────┬─────┘ └──────┬──────┘ └─────┬──────────┘
    │             │              │              │
┌───▼─────────────▼──────────────▼──────────────▼──────────────────┐
│ Infrastructure                                                   │
│  ONNX Runtime (mobile) · llama.cpp XCFramework · AVAudioEngine   │
│  AVAudioSession + MPNowPlayingInfoCenter · FileManager · Crypto  │
└──────────────────────────────────────────────────────────────────┘
```

Rules that keep this honest:

1. **One owner of the cursor.** `PlaybackCoordinator` is the only writer of `(chapter, sentence)`. TTS and translation read it; nothing else advances it.
2. **Actors off the main thread.** Ingestion, TTS and translation are `actor`s. Main thread does UI + audio graph only.
3. **Models are unloadable.** Each engine exposes `load()` / `unload()`; the coordinator unloads a model on memory warning or when idle > N minutes.
4. **Cache-or-derive.** Extracted text, translated sentences and synthesised audio are all caches keyed by content hash. Deleting cache never loses a book.

## 2. Xcode project layout

```
book_reader/
├── BookReader.xcodeproj
├── BookReader/
│   ├── App/
│   │   ├── BookReaderApp.swift
│   │   ├── AppTheme.swift              // .flxTheme(.ember) applied here
│   │   └── RootTabView.swift
│   ├── DesignSystem/                   // FLX foundation + components (unmodified source)
│   │   ├── Tokens/{FLXSpacing,FLXRadius,FLXBorderWidth,FLXOpacity,FLXTypography,FLXColors,FLXShadow}.swift
│   │   ├── Theme/{Color+Dynamic,FLXTheme,FLXThemeEnvironment}.swift
│   │   ├── Theme/Presets/FLXTheme+Ember.swift
│   │   └── Components/FLX{Button,Card,Badge,List,Item,Search,Picker,Slider,Toggle,Sheet,Empty,ProgressView,TextField,TextEditor,SegmentedControl,Skeleton,Toast,TabView}.swift
│   ├── Domain/
│   │   ├── Models/                     // SwiftData @Model types
│   │   ├── Cursor.swift                // SentenceRef, SentenceID
│   │   ├── NarrationPipeline.swift
│   │   ├── PlaybackCoordinator.swift
│   │   └── TranslationPrefetcher.swift
│   ├── Ingestion/
│   │   ├── BookDocument.swift          // protocol + Chapter/Sentence/Paragraph
│   │   ├── EncodingDetector.swift
│   │   ├── TxtImporter.swift
│   │   ├── EpubImporter.swift
│   │   ├── Fb2Importer.swift
│   │   ├── PdfImporter.swift
│   │   ├── SentenceSegmenter.swift
│   │   └── ImportService.swift
│   ├── Speech/
│   │   ├── TTSEngine.swift             // protocol: synthesize(text:voice:) -> PCM
│   │   ├── SupertonicEngine.swift      // ONNX Runtime + Swift sample from supertonic/swift
│   │   ├── PiperEngine.swift           // sherpa-onnx VITS
│   │   ├── CustomVoiceEngine.swift     // imported fine-tuned VITS — same sherpa-onnx path
│   │   ├── AudioGraph.swift            // AVAudioEngine, gapless queue
│   │   └── NowPlayingController.swift
│   ├── Translation/
│   │   ├── TranslationEngine.swift     // protocol
│   │   ├── AppleTranslationEngine.swift
│   │   ├── LlamaTranslationEngine.swift // Qwen3 GGUF via llama.swift
│   │   ├── QualityTranslationEngine.swift // Gemma 4 E2B (3.27 GB) or TranslateGemma 4B — RAM-gated
│   │   └── TranslationPrompt.swift     // context window + glossary + style
│   ├── Models/                         // model asset management (not SwiftData models)
│   │   ├── ModelManifest.swift
│   │   ├── ModelRegistry.swift
│   │   └── ModelDownloader.swift       // URLSession download, sha256 verify, disk layout
│   ├── Features/
│   │   ├── Library/ · Reader/ · Player/ · Filters/ · Voices/ · Settings/
│   └── Resources/
│       ├── models.json                 // manifest: ids, urls, sizes, sha256, RAM class, license
│       └── Assets.xcassets             // AccentColor = #10B981
├── BookReaderTests/
├── BookReaderUITests/
└── docs/ (this folder)
```

Dependencies (SPM): `ZIPFoundation`, `sherpa-onnx` (or ONNX Runtime XCFramework + thin wrapper), `llama.swift`. Nothing else.

## 3. Data model

```swift
@Model final class Book {
    @Attribute(.unique) var id: UUID
    var title: String; var author: String?
    var format: String            // epub | txt | pdf | fb2
    var sourcePath: String        // Application Support/Books/<id>/source.<ext>
    var textPath: String?         // normalized JSON of chapters
    var coverPath: String?
    var sourceLanguage: String    // BCP-47, e.g. "en"
    var importedAt: Date
    var lastOpenedAt: Date?
    var wordCount: Int
    var chapters: [Chapter]       // cascade delete
    var categories: [Category]    // many-to-many
    var tags: [Tag]               // many-to-many
    var progress: ReadingProgress?
    var settings: BookSettings?
}

@Model final class Chapter {
    var index: Int; var title: String?
    var sentenceIDs: [String]     // stable order
    var wordCount: Int
}

@Model final class ReadingProgress {
    var chapterIndex: Int
    var sentenceIndex: Int
    var audioSeconds: Double      // position inside the sentence
    var updatedAt: Date
    var finished: Bool
}

@Model final class Category { var name: String; var order: Int; var books: [Book] }
@Model final class Tag      { var name: String; var color: String?; var books: [Book] }

@Model final class BookSettings {              // per-book overrides
    var ttsModelID: String?
    var voiceID: String?
    var translationEngine: String?  // apple | qwen3-1.7b | qwen3-0.6b | gemma-4-e2b | translategemma-4b | off
    var targetLanguage: String?
    var extraPrompt: String?
    var speakingRate: Float
}

@Model final class CustomVoice {               // F14: trained on the Mac, imported as ONNX
    var id: UUID; var name: String
    var modelPath: String          // Voices/<id>/voice.onnx + tokens.txt + config.json
    var corpusPath: String?        // the recording corpus it was trained from (optional)
    var baseVoiceID: String        // which Piper checkpoint it was fine-tuned from
    var trainedOn: Date?           // set when the ONNX was imported
    var createdAt: Date
    var notes: String?
}

@Model final class InstalledModel {            // F8
    var id: String                 // "supertonic-3", "qwen3-1.7b-iq4xs", "gemma-4-e2b-q4km"
    var kind: String               // tts | llm | voice
    var version: String
    var localPath: String
    var bytes: Int64
    var sha256: String
    var ramClassGB: Int            // minimum device RAM this model is offered for (§2.3b)
    var installedAt: Date
}
```

`TranslationCache` and audio cache are **files**, not SwiftData rows — they are large, hash-named and purgeable:

```
Application Support/
├── Books/<bookID>/source.epub · text.json · cover.jpg
├── Audio/<bookID>/<sentenceHash>.<voiceHash>.wav     (LRU, capped)
├── Translations/<engineHash>/<sentenceHash>.txt       (bounded window per book)
└── Models/<modelID>/ …
```

## 4. Sentence identity

```swift
struct SentenceID: Hashable, Codable {   // stable across app restarts
    let bookID: UUID
    let chapter: Int
    let index: Int                        // position within chapter
}
// cache key = sha256(chapter+index+text+voiceID+engineID) — survives re-import of the same file
```
Progress is persisted as `SentenceID + audio offset`, so resume is exact even if the audio cache was purged.

## 5. The narration pipeline (the core loop)

```
cursor ──▶ NarrationPipeline.step()
              │  1. sentence = text(cursor)                    (original)
              │     if mode == translate: sentence = cache ▸ prefetcher.wait(cursor)
              │  2. audio = audioCache[hash] ▸ TTSEngine.synthesize(sentence)
              │  3. enqueue audio into AudioGraph
              │  4. enqueue (cursor, sentence) into HighlightQueue
              ▼
        AudioGraph plays gaplessly ──▶ playback position
              │
              └─▶ on sentence boundary: coordinator.advance()
                     ├─ persist progress
                     ├─ highlight follows
                     ├─ prefetcher.ensureWindow(ahead: 12 sentences)
                     └─ pipeline.prefetchAudio(depth: 3)
```

Parameters (tunable in Settings, defaults):

| Parameter | Default | Rationale |
|---|---|---|
| Audio prefetch depth | 3 sentences | covers ~10–15 s of listening |
| Translation lookahead | 12 sentences | ≥60 s of audio ahead of the voice |
| Low-water blocking | 2 sentences | stop before the voice runs out of translated text |
| Max cache audio | 500 MB | LRU purge |
| Audio format | 24 kHz mono PCM in memory, WAV on disk | TTS native rate |

Performance targets — **measured on an iPhone 14 in T053; numbers, method and
the twenty-minute runs are in [`07-performance.md`](07-performance.md)**:

- First audio after tapping Play: **0.000 s warm** (both engines — buffers are
  already scheduled) and **Piper 1.85–2.02 s / Supertonic 3.57–4.22 s cold**.
  Cold is model load plus the two buffered sentences the graph requires before
  it starts. A translated session with the on-device LLM is **30–39 s cold**
  (1 GB model load, a one-time 12 s first inference, the first translated
  window) and 0.000 s warm; the fix is prefetch-on-open, not a faster cold path.
- No audible gap between sentences: the shipping 6 GB stack produced **1.16 s
  of silence in twenty minutes over 288 boundaries** (mean 4 ms, worst 53 ms
  which is the callback’s sampling error, zero stalls > 200 ms).
- Translation lag never causes a pause after the first 30 s of playback:
  translation costs **11–52 %** of the speaking time, so the 12-sentence
  lookahead fills instead of draining. Supertonic + 1.7B on a 6 GB phone is the
  exception (29 stalls in twenty minutes) and stays hidden on that device.
- Steady-state memory: **1 820 MB** with Qwen3-1.7B + Supertonic and
  **1 078 MB** with Qwen3-0.6B + Piper — both inside the envelope in
  `00-analysis.md` §2.3b, measured with the audio buffer alive.

## 6. Engine protocols (the seams that de-risk the project)

```swift
protocol TTSEngine: AnyObject {
    static var engineID: String { get }
    var requiresModelID: String { get }
    func load(progress: (Double) -> Void) async throws
    func unload()
    func voices() -> [Voice]                          // id, name, language, gender
    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] // 24 kHz mono
}

protocol TranslationEngine: AnyObject {
    static var engineID: String { get }
    static var maxContextSentences: Int { get }       // 0 = not promptable (Apple)
    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String]
}
// TranslationContext = { targetLanguage, previousSentences[], bookTitle, glossary[], extraPrompt }
```

Because both are protocols with a manifest-driven model ID, Q1 (Supertonic vs Piper), Q2 (preset vs custom voice) and Q3 (translation tier) are **configuration changes, not rewrites**. That is the point of the design.

## 7. Background audio contract

- `AVAudioSession` category `.playback`, mode `.spokenAudio`, `setActive(true)` on first play.
- Keep the audio graph alive between sentences: silence-padded buffers, never tear down the engine on pause (resume must be instant).
- `MPNowPlayingInfoCenter`: title, author, cover, elapsed/duration of the **chapter**, `MPNowPlayingInfoPropertyPlaybackRate`.
- `MPRemoteCommandCenter`: play, pause, toggle, skip forward/back = **±1 sentence** (not ±15 s — sentence is the unit, D2).
- Interruptions: pause on `.began`, resume only if we were playing on `.ended` with `.shouldResume`; route change to speaker → pause if headphones unplugged (standard behaviour, prevents public embarrassment).

## 8. Test strategy

| Layer | How |
|---|---|
| Importers | Fixture books per format (en + uk, utf-8 + cp1251), assert chapter/sentence counts and no mojibake |
| Segmenter | Table-driven cases: "Mr. Smith", "e.g.", "1890-ті", «…», ellipses, abbreviations |
| Cursor/pipeline | Simulated clock: assert advance/highlight/cache ordering without audio |
| Engines | Protocol-level fakes; real models exercised manually on device (documented in T053) |
| UI | XCUITest smoke: import → play → pause → resume → filter |
| Audio | AVAudioEngine offline render to assert gapless concatenation |

Anything requiring a real model runs **on hardware**, never in the simulator (MLX/ONNX GPU paths are device-only).
