#if !targetEnvironment(simulator)
import AVFoundation
import Combine
import Foundation
import SwiftData
import Testing
import UIKit
@testable import BookReader

/// T053: the performance and memory pass. Every line it prints is quoted in
/// `docs/07-performance.md`; this is the measurement harness the doc depends on,
/// not a behaviour test. Device only: the simulator has no GPU path for the
/// ONNX/llama runtimes, different memory accounting and no thermal state.
///
/// ```
/// xcodebuild test -scheme BookReader -destination 'id=<device>' \
///   -only-testing:BookReaderTests/PerformancePassDeviceTests
/// ```
@Suite("T053 performance pass on device", .serialized)
@MainActor
struct PerformancePassDeviceTests {
    private struct Corpus: Decodable {
        let en: [String]
        let uk: [String]
    }

    private final class BundleToken {}

    /// Observation counts are written from notification handlers.
    private final class WarningCounter: @unchecked Sendable {
        var value = 0
    }

    private let storageRoot = ModelRegistry.defaultStorageRoot

    private static let supertonicID = "supertonic-3"
    private static let piperUKID = "piper-uk-medium"
    private static let piperENID = "piper-en-medium"
    private static let qwen06ID = "qwen3-0.6b"
    private static let qwen17ID = "qwen3-1.7b-iq4xs"
    private static let gemmaID = "gemma-4-e2b-q4km"

    // MARK: - Measurement primitives

    private struct VM {
        let resident: UInt64
        let footprint: UInt64
    }

    /// `resident_size` counts mmap'd GGUF/ONNX pages, which is what a RAM class
    /// must justify; `phys_footprint` is what Xcode's gauge and jetsam watch.
    private func vm() -> VM {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return VM(resident: 0, footprint: 0) }
        return VM(resident: UInt64(info.resident_size), footprint: UInt64(info.phys_footprint))
    }

    private func availMB() -> Int64 { Int64(os_proc_available_memory()) / 1_048_576 }

    private func mb(_ bytes: UInt64) -> UInt64 { bytes / 1_048_576 }
    private func mb(_ bytes: Int64) -> Int64 { bytes / 1_048_576 }

    private func thermalRank() -> Int {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: 0
        case .fair: 1
        case .serious: 2
        case .critical: 3
        @unknown default: 3
        }
    }

    private func thermalName() -> String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }

    private func deviceClass() -> Int {
        ModelRegistry.ramClass(for: ProcessInfo.processInfo.physicalMemory)
    }

    // MARK: - Fixtures and provisioning

    private func corpus() throws -> Corpus {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(
            forResource: "sample-20-sentences",
            withExtension: "json",
            subdirectory: "Fixtures/translation"
        ) ?? bundle.url(forResource: "sample-20-sentences", withExtension: "json")
        return try JSONDecoder().decode(Corpus.self, from: try Data(contentsOf: #require(url)))
    }

    private func manifest() throws -> ModelManifest {
        let url = try #require(Bundle.main.url(forResource: "models", withExtension: "json"))
        return try ModelManifest.decode(try Data(contentsOf: url))
    }

    private func ttsPresent(_ id: String) -> Bool {
        switch id {
        case Self.supertonicID:
            return !SupertonicEngine.catalog(storageRoot: storageRoot).isEmpty
        case Self.piperUKID:
            return !PiperEngine.catalog(storageRoot: storageRoot).isEmpty
        case Self.piperENID:
            return PiperEngine.catalog(storageRoot: storageRoot)
                .contains { $0.language.hasPrefix("en") }
        default:
            return false
        }
    }

    /// Downloads through the production registry so the file passes the same
    /// checksum and lands in the same install folder the app reads.
    private func provision(id: String, isPresent: @escaping () -> Bool) async throws {
        guard !isPresent() else { return }
        let manifest = try manifest()
        let model = try #require(manifest.model(id: id))
        print("T053 provision start id=\(id) bytes=\(model.bytes)")
        let container = try ModelContainer.app(inMemory: true)
        let registry = ModelRegistry(
            manifest: manifest,
            context: ModelContext(container),
            storageRoot: storageRoot
        )
        registry.startDownload(id)
        let deadline = Date().addingTimeInterval(900)
        while Date() < deadline {
            try await Task.sleep(for: .seconds(1))
            if case .failed(let message) = registry.rows.first(where: { $0.id == id })?.phase {
                throw LlamaRunnerError.modelLoadFailed("download failed: \(message)")
            }
            if isPresent() {
                print("T053 provision done id=\(id)")
                return
            }
        }
        throw LlamaRunnerError.modelMissing(id)
    }

    private func provisionTTS(_ id: String) async throws {
        try await provision(id: id) { [self] in ttsPresent(id) }
    }

    private func installedRow(for model: ModelEntry) throws -> InstalledModel {
        let url = try #require(
            LlamaTranslationEngine.installedModelPath(modelID: model.id, storageRoot: storageRoot),
            "install \(model.id) before running"
        )
        return InstalledModel(
            id: model.id,
            kind: model.kind.rawValue,
            version: model.version,
            localPath: url.deletingLastPathComponent().path,
            bytes: model.bytes,
            sha256: model.sha256,
            ramClassGB: model.ramClass
        )
    }

    private func ttsEngine(_ id: String) -> TTSEngine {
        id == Self.supertonicID
            ? SupertonicEngine(storageRoot: storageRoot)
            : PiperEngine(storageRoot: storageRoot)
    }

    private func llmEngine(_ id: String) async throws -> LlamaTranslationEngine {
        let model = try #require(try manifest().model(id: id))
        return LlamaTranslationEngine(model: model, installed: try installedRow(for: model))
    }

    private func document(_ texts: [String], bookID: UUID) -> BookDocument {
        BookDocument(chapters: [
            BookDocument.Chapter(
                index: 0,
                title: "Chapter 0",
                paragraphs: [
                    Paragraph(sentences: texts.enumerated().map { offset, text in
                        Sentence(
                            id: SentenceID(bookID: bookID, chapter: 0, index: offset),
                            text: text
                        )
                    })
                ]
            )
        ])
    }

    private func voice(_ engine: TTSEngine, language: String) -> String? {
        engine.voices().first { $0.language.hasPrefix(language) }?.id
    }

    private func waitForPlaying(
        _ coordinator: PlaybackCoordinator,
        timeout: TimeInterval
    ) async -> Double? {
        let started = Date()
        while Date().timeIntervalSince(started) < timeout {
            if coordinator.state == .playing {
                return Date().timeIntervalSince(started)
            }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return nil
    }

    // MARK: - Step 2: the RAM envelope, one stack per process

    private struct Stack {
        let name: String
        let tts: String?
        let llm: String?
        let budgetMB: Int?
    }

    private static let stacks: [Stack] = [
        Stack(name: "piper", tts: piperUKID, llm: nil, budgetMB: nil),
        Stack(name: "piper+qwen0.6b", tts: piperUKID, llm: qwen06ID, budgetMB: 1_100),
        Stack(name: "qwen0.6b-alone", tts: nil, llm: qwen06ID, budgetMB: nil),
        Stack(name: "supertonic", tts: supertonicID, llm: nil, budgetMB: nil),
        Stack(name: "supertonic+qwen0.6b", tts: supertonicID, llm: qwen06ID, budgetMB: nil),
        Stack(name: "qwen1.7b-alone", tts: nil, llm: qwen17ID, budgetMB: nil),
        Stack(name: "supertonic+qwen1.7b", tts: supertonicID, llm: qwen17ID, budgetMB: 1_900),
        Stack(name: "gemma-alone", tts: nil, llm: gemmaID, budgetMB: 1_900),
    ]

    /// One stack per process. `resident_size` does not return to the clean
    /// baseline after a model unloads — clean file-backed pages stay counted
    /// until memory pressure — so two stacks in one process charge the second
    /// for the first. `T053_STACK` picks the row and each run launches a fresh
    /// app: `TEST_RUNNER_T053_STACK=piper+qwen0.6b xcodebuild test-without-building …`.
    @Test(.timeLimit(.minutes(10)))
    func measuresOneStackInAFreshProcess() async throws {
        let corpus = try corpus()
        let deviceClass = self.deviceClass()
        let baseline = vm()
        print(String(
            format: "T053 device physical_memory=%llu ram_class=%d clean_resident_mb=%llu clean_footprint_mb=%llu avail_mb=%lld",
            ProcessInfo.processInfo.physicalMemory, deviceClass,
            mb(baseline.resident), mb(baseline.footprint), availMB()
        ))

        let name = ProcessInfo.processInfo.environment["T053_STACK"] ?? ""
        guard let stack = Self.stacks.first(where: { $0.name == name }) else {
            print("T053 stack=unset verdict=SKIPPED set TEST_RUNNER_T053_STACK to one of \(Self.stacks.map(\.name).joined(separator: ","))")
            return
        }
        if let llmID = stack.llm {
            let model = try #require(try manifest().model(id: llmID))
            if model.ramClass > deviceClass {
                print(String(
                    format: "T053 stack=%@ verdict=NOT_RUN model_ram_class=%d device_ram_class=%d file_bytes=%llu avail_mb=%lld",
                    stack.name, model.ramClass, deviceClass, model.bytes, availMB()
                ))
                return
            }
            try await provision(id: llmID) { [self] in
                LlamaTranslationEngine.installedModelPath(modelID: llmID, storageRoot: storageRoot) != nil
            }
        }
        if let ttsID = stack.tts { try await provisionTTS(ttsID) }

        var tts: TTSEngine?
        var ttsLoad = 0.0
        if let ttsID = stack.tts {
            let engine = ttsEngine(ttsID)
            let started = Date()
            try await engine.load { _ in }
            ttsLoad = Date().timeIntervalSince(started)
            tts = engine
        }
        var llm: LlamaTranslationEngine?
        var llmLoad = 0.0
        if let llmID = stack.llm {
            let engine = try await llmEngine(llmID)
            let started = Date()
            try await engine.load()
            llmLoad = Date().timeIntervalSince(started)
            llm = engine
        }
        let loaded = vm()
        print(String(
            format: "T053 stack=%@ loaded tts_load=%.2f llm_load=%.2f resident_mb=%llu footprint_mb=%llu avail_mb=%lld",
            stack.name, ttsLoad, llmLoad, mb(loaded.resident), mb(loaded.footprint), availMB()
        ))

        var peakResident = loaded.resident
        var peakFootprint = loaded.footprint
        var availMin = availMB()
        var heldAudio = 0
        var held: [[Float]] = []
        let enSentence = Sentence(
            id: SentenceID(bookID: UUID(), chapter: 0, index: 0),
            text: corpus.en[0]
        )
        let ukText = corpus.uk[0]
        let context = TranslationContext(
            sourceLanguage: "en",
            targetLanguage: "uk",
            chapterTitle: "Розділ 1",
            bookTitle: "Тіні забутих предків"
        )
        // Two passes: the first pays prompt evaluation, the second is steady.
        for _ in 0..<2 {
            if let tts, let voice = self.voice(tts, language: "uk") {
                let samples = try await tts.synthesize(ukText, voice: voice, rate: 1)
                held.append(samples)
                heldAudio += samples.count
            }
            if let llm {
                _ = try? await llm.translate([enSentence], context: context)
            }
            let current = vm()
            peakResident = max(peakResident, current.resident)
            peakFootprint = max(peakFootprint, current.footprint)
            availMin = min(availMin, availMB())
        }
        try await Task.sleep(for: .seconds(3))
        let steady = vm()
        held.removeAll()

        let budgetMB = stack.budgetMB
        let meetsResident = budgetMB.map { mb(steady.resident) <= UInt64($0) } ?? true
        let meetsFootprint = budgetMB.map { mb(steady.footprint) <= UInt64($0) } ?? true
        print(String(
            format: """
            T053 stack=%@ peak_resident_mb=%llu peak_footprint_mb=%llu             steady_resident_mb=%llu steady_footprint_mb=%llu             delta_resident_mb=%llu avail_min_mb=%lld held_audio_s=%.1f \
            budget_mb=%@ meets_resident=%@ meets_footprint=%@
            """,
            stack.name, mb(peakResident), mb(peakFootprint),
            mb(steady.resident), mb(steady.footprint),
            mb(peakResident - baseline.resident), availMin,
            Double(heldAudio) / TTSAudioFormat.sampleRate,
            budgetMB.map { String($0) } ?? "n/a",
            meetsResident ? "YES" : "NO", meetsFootprint ? "YES" : "NO"
        ))

        llm?.unload()
        tts?.unload()
        try await Task.sleep(for: .seconds(2))
        print(String(
            format: "T053 stack=%@ unloaded resident_mb=%llu avail_mb=%lld",
            stack.name, mb(vm().resident), availMB()
        ))
    }

    // MARK: - Step 1: first audio, warm and cold

    @Test(.timeLimit(.minutes(20)))
    func recordsFirstAudioLatency() async throws {
        let corpus = try corpus()
        try await provisionTTS(Self.supertonicID)
        try await provisionTTS(Self.piperUKID)
        let texts = Array(corpus.uk.prefix(6))

        for ttsID in [Self.supertonicID, Self.piperUKID] {
            let label = ttsID == Self.supertonicID ? "supertonic" : "piper"
            // Cold is the Play tap with nothing resident: the model loads, then
            // the first two sentences are synthesised. Production does exactly
            // this order (engine load → voice → coordinator → play).
            let engine = ttsEngine(ttsID)
            let coldStarted = Date()
            try await engine.load { _ in }
            let loadSeconds = Date().timeIntervalSince(coldStarted)
            let bookID = UUID()
            let coordinator = PlaybackCoordinator(
                document: document(texts, bookID: bookID),
                queue: SynthesisQueue(engine: engine, cache: AudioCache(root: temporaryCacheRoot())),
                graph: AudioGraph(),
                voice: voice(engine, language: "uk") ?? "",
                language: "uk",
                depth: 2
            )
            coordinator.onError = { _, error in
                print("T053 first_audio error=\(error.localizedDescription)")
            }
            coordinator.play()
            let played = await waitForPlaying(coordinator, timeout: 30)
            print(String(
                format: "T053 first_audio engine=%@ mode=narration state=cold load_s=%.2f play_s=%.2f total_s=%.2f peak_footprint_mb=%llu",
                label, loadSeconds, played ?? -1,
                Date().timeIntervalSince(coldStarted), mb(vm().footprint)
            ))

            // Warm is pause → play with the model loaded and buffers scheduled.
            coordinator.pause()
            try await Task.sleep(for: .milliseconds(300))
            coordinator.play()
            let warm = await waitForPlaying(coordinator, timeout: 10)
            print(String(
                format: "T053 first_audio engine=%@ mode=narration state=warm play_s=%.3f",
                label, warm ?? -1
            ))
            coordinator.pause()
            engine.unload()
        }

        // Translated: the Play tap also waits for the language model and the
        // first translated sentence, the slowest legal cold start.
        let deviceClass = self.deviceClass()
        let llmID = deviceClass >= 6 ? Self.qwen17ID : Self.qwen06ID
        if let model = try manifest().model(id: llmID), model.ramClass <= deviceClass {
            try await provision(id: llmID) { [self] in
                LlamaTranslationEngine.installedModelPath(modelID: llmID, storageRoot: storageRoot) != nil
            }
            let tts = SupertonicEngine(storageRoot: storageRoot)
            let llm = try await llmEngine(llmID)
            let started = Date()
            try await tts.load { _ in }
            let ttsLoad = Date().timeIntervalSince(started)
            let llmStarted = Date()
            try await llm.load()
            let llmLoad = Date().timeIntervalSince(llmStarted)
            let prefetcher = TranslationPrefetcher(engine: llm, cache: nil, lookahead: 12, lowWater: 2)
            let bookID = UUID()
            let coordinator = PlaybackCoordinator(
                document: document(Array(corpus.en.prefix(6)), bookID: bookID),
                queue: SynthesisQueue(engine: tts, cache: AudioCache(root: temporaryCacheRoot())),
                graph: AudioGraph(),
                voice: voice(tts, language: "uk") ?? "",
                language: "uk",
                prefetcher: prefetcher,
                narrationMode: .translatedNarration,
                translationContexts: [
                    0: TranslationContext(
                        sourceLanguage: "en",
                        targetLanguage: "uk",
                        chapterTitle: "Розділ 1",
                        bookTitle: "Тіні забутих предків"
                    ),
                ],
                depth: 2
            )
            coordinator.onError = { _, error in
                print("T053 first_audio translated_error=\(error.localizedDescription)")
            }
            coordinator.play()
            let played = await waitForPlaying(coordinator, timeout: 60)
            print(String(
                format: "T053 first_audio engine=supertonic mode=translated state=cold tts_load_s=%.2f llm_load_s=%.2f play_s=%.2f total_s=%.2f llm=%@ peak_footprint_mb=%llu",
                ttsLoad, llmLoad, played ?? -1,
                Date().timeIntervalSince(started), llmID, mb(vm().footprint)
            ))
            coordinator.pause()
            try await Task.sleep(for: .milliseconds(300))
            coordinator.play()
            let warm = await waitForPlaying(coordinator, timeout: 10)
            print(String(
                format: "T053 first_audio engine=supertonic mode=translated state=warm play_s=%.3f",
                warm ?? -1
            ))
            coordinator.pause()
            tts.unload()
            llm.unload()
        }
    }

    // MARK: - Step 4: translation throughput against the speaking rate

    @Test(.timeLimit(.minutes(25)))
    func recordsTranslationThroughputVersusSpeakingRate() async throws {
        let corpus = try corpus()
        let deviceClass = self.deviceClass()
        try await provisionTTS(Self.supertonicID)
        try await provisionTTS(Self.piperUKID)

        // Speaking rate is a property of the TTS engine and language, not of the
        // tier, so it is measured once and reused for every tier.
        var audioSeconds: [String: Double] = [:]
        for ttsID in [Self.supertonicID, Self.piperUKID] {
            let label = ttsID == Self.supertonicID ? "supertonic" : "piper"
            let engine = ttsEngine(ttsID)
            try await engine.load { _ in }
            for (language, texts) in [("uk", corpus.uk), ("en", corpus.en)] {
                guard let voice = voice(engine, language: language) else {
                    print("T053 speaking_rate engine=\(label) language=\(language) verdict=SKIPPED voice_missing")
                    continue
                }
                var audio = 0.0
                var wall = 0.0
                let sample = Array(texts.prefix(5))
                for text in sample {
                    let started = Date()
                    let samples = try await engine.synthesize(text, voice: voice, rate: 1)
                    wall += Date().timeIntervalSince(started)
                    audio += Double(samples.count) / TTSAudioFormat.sampleRate
                }
                let meanAudio = audio / Double(sample.count)
                audioSeconds["\(label)-\(language)"] = meanAudio
                print(String(
                    format: "T053 speaking_rate engine=%@ language=%@ audio_s=%.2f synth_s=%.2f rtf=%.2f",
                    label, language, meanAudio, wall / Double(sample.count),
                    wall / max(audio, 0.001)
                ))
            }
            engine.unload()
        }

        for tier in [Self.qwen06ID, Self.qwen17ID] {
            let model = try #require(try manifest().model(id: tier))
            guard model.ramClass <= deviceClass else {
                print("T053 throughput tier=\(tier) verdict=SKIPPED ram_class=\(model.ramClass)")
                continue
            }
            try await provision(id: tier) { [self] in
                LlamaTranslationEngine.installedModelPath(modelID: tier, storageRoot: storageRoot) != nil
            }
            let engine = try await llmEngine(tier)
            for (direction, texts, source, target) in [
                ("en-uk", corpus.en, "en", "uk"),
                ("uk-en", corpus.uk, "uk", "en"),
            ] {
                let context = TranslationContext(
                    sourceLanguage: source,
                    targetLanguage: target,
                    chapterTitle: "Розділ 1",
                    bookTitle: "Тіні забутих предків"
                )
                var seconds: [Double] = []
                var failures = 0
                let sample = Array(texts.prefix(6))
                for (index, text) in sample.enumerated() {
                    let sentence = Sentence(
                        id: SentenceID(bookID: UUID(), chapter: 0, index: index),
                        text: text
                    )
                    let started = Date()
                    do {
                        _ = try await engine.translate([sentence], context: context)
                    } catch {
                        failures += 1
                    }
                    seconds.append(Date().timeIntervalSince(started))
                }
                let cold = seconds.first ?? 0
                let warm = seconds.dropFirst()
                let warmMean = warm.reduce(0, +) / Double(max(warm.count, 1))
                let audio = audioSeconds["supertonic-\(target)"] ?? 0
                let ratio = audio > 0 ? warmMean / audio : -1
                let verdict = ratio < 0
                    ? "UNKNOWN"
                    : (ratio <= 1 ? "SUSTAINS" : (ratio <= 1.2 ? "MARGINAL" : "FALLS_BEHIND"))
                print(String(
                    format: "T053 throughput tier=%@ dir=%@ cold_s=%.2f warm_s=%.2f audio_s=%.2f ratio=%.2f failures=%d verdict=%@",
                    tier, direction, cold, warmMean, audio, ratio, failures, verdict
                ))
            }
            engine.unload()
        }
    }

    // MARK: - Step 3: the memory warning frees the language model

    @Test(.timeLimit(.minutes(10)))
    func memoryWarningUnloadsTheLanguageModel() async throws {
        let deviceClass = self.deviceClass()
        let llmID = deviceClass >= 6 ? Self.qwen17ID : Self.qwen06ID
        try await provision(id: llmID) { [self] in
            LlamaTranslationEngine.installedModelPath(modelID: llmID, storageRoot: storageRoot) != nil
        }
        let llm = try await llmEngine(llmID)
        try await llm.load()
        let residentLoaded = vm().resident
        let availLoaded = availMB()
        let loaded = llm.isLoaded

        // `UIApplication.didReceiveMemoryWarningNotification` is the same
        // notification the OS posts to the app; nothing public can force a real
        // jetsam warning on device, so this exercises the handler the OS calls.
        NotificationCenter.default.post(
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
        let deadline = Date().addingTimeInterval(10)
        while llm.isLoaded, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let residentAfter = vm().resident
        let availAfter = availMB()
        print(String(
            format: "T053 memory_warning llm=%@ loaded_before=%d resident_before_mb=%llu resident_after_mb=%llu avail_before_mb=%lld avail_after_mb=%lld freed_mb=%lld unloaded=%@",
            llmID, loaded ? 1 : 0, mb(residentLoaded), mb(residentAfter),
            availLoaded, availAfter, mb(Int64(residentLoaded) - Int64(residentAfter)),
            llm.isLoaded ? "NO" : "YES"
        ))
        #expect(!llm.isLoaded, "the memory-warning handler must free the language model")
        llm.unload()

        // The TTS engine is the other half of the budget; Supertonic already
        // drops its ONNX sessions on the same notification.
        let ttsID = Self.supertonicID
        if ttsPresent(ttsID) {
            let tts = SupertonicEngine(storageRoot: storageRoot)
            try await tts.load { _ in }
            let before = vm().resident
            NotificationCenter.default.post(
                name: UIApplication.didReceiveMemoryWarningNotification,
                object: nil
            )
            try await Task.sleep(for: .milliseconds(500))
            let after = vm().resident
            print(String(
                format: "T053 memory_warning tts=%@ resident_before_mb=%llu resident_after_mb=%llu freed_mb=%lld",
                ttsID, mb(before), mb(after), mb(Int64(before) - Int64(after))
            ))
            tts.unload()
        }
    }

    // MARK: - Steps 1 and 2 together: the twenty-minute soak

    @Test(.timeLimit(.minutes(45)))
    func sustainsTwentyMinutesOfTranslatedPlayback() async throws {
        let corpus = try corpus()
        // The 6 GB shipping stack is Piper + 0.6B; the 8 GB stack is Supertonic
        // + 1.7B. `TEST_RUNNER_T053_SOAK=supertonic+qwen1.7b` measures the
        // heavier one on whatever phone is attached.
        let heavy = ProcessInfo.processInfo.environment["T053_SOAK"] == "supertonic+qwen1.7b"
        let llmID = heavy ? Self.qwen17ID : Self.qwen06ID
        let ttsID = heavy ? Self.supertonicID : Self.piperUKID
        try await provisionTTS(ttsID)
        try await provisionTTS(Self.piperENID)

        // Let the phone cool from the previous run so the comparison between
        // stacks starts from the same thermal state.
        try await Task.sleep(for: .seconds(60))
        print("T053 soak cool_down thermal=\(thermalName())")
        try await provision(id: llmID) { [self] in
            LlamaTranslationEngine.installedModelPath(modelID: llmID, storageRoot: storageRoot) != nil
        }

        // 900 distinct lines: the audio cache cannot shortcut synthesis and the
        // translation runs under `cache: nil`, so the language model is hot for
        // the whole twenty minutes — the worst case for memory and thermals.
        let tails = [
            "Тихо", "Раптом", "Знову", "Потім", "Далі", "Мовчки", "Швидко", "Повільно",
            "Спокійно", "Темно", "Світло", "Холодно", "Тепло", "Сумно", "Весело",
            "Далеко", "Близько", "Вгорі", "Внизу", "Ліворуч", "Праворуч", "Уранці",
            "Увечері", "Уночі", "Навесні", "Улітку", "Восени", "Узимку", "Удома",
            "У лісі", "У полі", "На горі", "Біля річки", "За вікном", "Надворі",
            "У кімнаті", "У саду", "На дорозі", "У місті", "У селі", "У книзі",
            "У листі", "У спогаді", "У думці", "Наприкінці",
        ]
        let texts = (0..<900).map { index in
            "\(tails[index % tails.count]) \(corpus.uk[index % corpus.uk.count])"
        }
        print("T053 soak corpus sentences=\(texts.count) distinct_tails=\(tails.count)")

        let tts: TTSEngine = heavy
            ? SupertonicEngine(storageRoot: storageRoot)
            : PiperEngine(storageRoot: storageRoot)
        let ttsStart = Date()
        try await tts.load { _ in }
        let ttsLoad = Date().timeIntervalSince(ttsStart)
        let llm = try await llmEngine(llmID)
        let llmStart = Date()
        try await llm.load()
        let llmLoad = Date().timeIntervalSince(llmStart)
        print(String(
            format: "T053 soak loaded tts=%@ tts_load=%.2f llm=%@ llm_load=%.2f footprint_mb=%llu avail_mb=%lld thermal=%@",
            heavy ? "supertonic" : "piper", ttsLoad, llmID, llmLoad,
            mb(vm().footprint), availMB(), thermalName()
        ))

        let prefetcher = TranslationPrefetcher(engine: llm, cache: nil, lookahead: 12, lowWater: 2)
        let bookID = UUID()
        let graph = AudioGraph()
        let coordinator = PlaybackCoordinator(
            document: document(texts, bookID: bookID),
            queue: SynthesisQueue(engine: tts, cache: AudioCache(root: temporaryCacheRoot()), depth: 3),
            graph: graph,
            voice: voice(tts, language: "en") ?? voice(tts, language: "uk") ?? "",
            language: "en",
            prefetcher: prefetcher,
            narrationMode: .translatedNarration,
            translationContexts: [
                0: TranslationContext(
                    sourceLanguage: "uk",
                    targetLanguage: "en",
                    chapterTitle: "Chapter 0",
                    bookTitle: "Тіні забутих предків"
                ),
            ],
            depth: 2
        )

        UIDevice.current.isBatteryMonitoringEnabled = true
        UIApplication.shared.isIdleTimerDisabled = true
        try await Task.sleep(for: .seconds(1))
        let batteryStart = UIDevice.current.batteryLevel
        let powerStart = UIDevice.current.batteryState

        let warningCounter = WarningCounter()
        let warningToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { _ in warningCounter.value += 1 }
        defer { NotificationCenter.default.removeObserver(warningToken) }

        // An audible gap is wall-clock time with no rendered frames: the player
        // node's own timeline is the ground truth, not a timer.
        var gaps: [(at: Double, seconds: Double)] = []
        var lastDate = Date()
        var lastFrames = graph.audibleFrames
        var boundaries = 0
        var lastCursor: SentenceID?
        let started = Date()
        let cursorSink = coordinator.$cursor.sink { next in
            let now = Date()
            let frames = graph.audibleFrames
            if let from = lastFrames, let to = frames, next != nil, next != lastCursor {
                let wall = now.timeIntervalSince(lastDate)
                let audio = Double(to - from) / TTSAudioFormat.sampleRate
                gaps.append((at: now.timeIntervalSince(started), seconds: max(0, wall - audio)))
                boundaries += 1
            }
            lastCursor = next
            lastDate = now
            lastFrames = frames
        }

        coordinator.play()
        guard await waitForPlaying(coordinator, timeout: 60) != nil else {
            cursorSink.cancel()
            print("T053 soak verdict=FAILED reason=no_first_audio")
            Issue.record("no audio within 60 s")
            throw CancellationError()
        }

        var peakResident = vm().resident
        var peakFootprint = vm().footprint
        var availMin = availMB()
        var thermalMax = thermalRank()
        var thermalSamples: [Int: Int] = [:]
        var idleStreak = 0
        let duration: TimeInterval = 20 * 60
        while Date().timeIntervalSince(started) < duration {
            try await Task.sleep(for: .seconds(5))
            let current = vm()
            peakResident = max(peakResident, current.resident)
            peakFootprint = max(peakFootprint, current.footprint)
            availMin = min(availMin, availMB())
            let rank = thermalRank()
            thermalMax = max(thermalMax, rank)
            thermalSamples[rank, default: 0] += 1
            if coordinator.state == .playing {
                idleStreak = 0
            } else {
                idleStreak += 1
                if idleStreak == 6 {
                    print("T053 soak state=idle for 30 s at sentence=\(coordinator.cursor?.index ?? -1), restarting")
                    coordinator.play()
                }
            }
        }
        let elapsed = Date().timeIntervalSince(started)
        cursorSink.cancel()
        coordinator.pause()
        try await Task.sleep(for: .seconds(1))
        let batteryEnd = UIDevice.current.batteryLevel
        let powerEnd = UIDevice.current.batteryState
        UIApplication.shared.isIdleTimerDisabled = false
        tts.unload()
        llm.unload()

        let totalGap = gaps.reduce(0) { $0 + $1.seconds }
        let maxGap = gaps.map(\.seconds).max() ?? 0
        let afterThirty = gaps.filter { $0.at > 30 }.reduce(0) { $0 + $1.seconds }
        let stalls = gaps.filter { $0.seconds > 0.2 }.count
        let firstFive = gaps.filter { $0.at <= 300 }.reduce(0) { $0 + $1.seconds }
        let lastFive = gaps.filter { $0.at > elapsed - 300 }.reduce(0) { $0 + $1.seconds }
        let drainable = powerStart == .unplugged && powerEnd == .unplugged
        let drain = drainable && batteryStart >= 0 && batteryEnd >= 0
            ? (Double(batteryStart) - Double(batteryEnd)) * 100
            : -1
        let perHour = drainable && drain > 0 ? drain / elapsed * 3600 : -1
        print(String(
            format: """
            T053 soak stack=%@+%@ minutes=%.1f survived=YES boundaries=%d \
            peak_resident_mb=%llu peak_footprint_mb=%llu avail_min_mb=%lld \
            gap_total_s=%.2f gap_max_ms=%.0f gap_after30s_s=%.2f stalls=%d \
            gap_first5_s=%.2f gap_last5_s=%.2f thermal_max=%@ thermal_nominal_samples=%d \
            thermal_serious_samples=%d battery_start=%.0f%% battery_end=%.0f%% \
            battery_drain_pct=%.1f drain_per_hour_pct=%.1f power_start=%@ power_end=%@ \
            memory_warnings=%d
            """,
            heavy ? "supertonic" : "piper", llmID, elapsed / 60, boundaries,
            mb(peakResident), mb(peakFootprint), availMin,
            totalGap, maxGap * 1000, afterThirty, stalls,
            firstFive, lastFive, thermalMax == 2 ? "serious" : (thermalMax == 1 ? "fair" : "nominal"),
            thermalSamples[0] ?? 0, thermalSamples[2, default: 0] + thermalSamples[3, default: 0],
            batteryStart * 100, batteryEnd * 100, drain, perHour,
            powerStart == .unplugged ? "unplugged" : (powerStart == .charging ? "charging" : "other"),
            powerEnd == .unplugged ? "unplugged" : (powerEnd == .charging ? "charging" : "other"),
            warningCounter.value
        ))
        #expect(boundaries > 20, "twenty minutes of narration must cover many boundaries")
    }

    private func temporaryCacheRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("T053-audio-\(UUID().uuidString)", isDirectory: true)
    }
}
#endif
