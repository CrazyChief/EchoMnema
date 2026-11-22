#if !targetEnvironment(simulator)
import Foundation
import os
import SwiftData
import Testing
@testable import BookReader

/// T046: the fixed-corpus bake-off. Every line it prints is quoted in
/// `docs/05-translation-bakeoff.md`; nothing here is a unit test of behaviour,
/// it is the measurement harness the doc depends on.
///
/// Usage (device only, models are downloaded once into Application Support):
/// ```
/// xcodebuild test -scheme BookReader -destination 'id=<device>' \
///   -only-testing:BookReaderTests/TranslationBakeoffDeviceTests
/// ```
@Suite("T046 bake-off on device")
struct TranslationBakeoffDeviceTests {
    private struct Corpus: Decodable {
        let en: [String]
        let uk: [String]
    }

    private final class BundleToken {}

    private let storageRoot = ModelRegistry.defaultStorageRoot

    /// Xcode's memory gauge for this process. `os_proc_available_memory()`
    /// under-reports an mmap'd GGUF (its pages are clean and file-backed) and
    /// so does `phys_footprint`; `resident_size` counts everything actually
    /// in RAM, which is the peak `ramClass` must justify.
    private func vmBytes() -> (resident: UInt64, dirty: UInt64) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, 0) }
        return (UInt64(info.resident_size), UInt64(info.phys_footprint))
    }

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

    private func sentences(_ texts: [String], language: String) -> (input: [Sentence], context: TranslationContext) {
        let input = texts.enumerated().map {
            Sentence(id: SentenceID(bookID: UUID(), chapter: 0, index: $0.offset), text: $0.element)
        }
        let context = TranslationContext(
            sourceLanguage: language,
            targetLanguage: language == "uk" ? "en" : "uk",
            chapterTitle: "Розділ 1",
            bookTitle: "Тіні забутих предків",
            bookAuthor: "Михайло Коцюбинський"
        )
        return (input, context)
    }

    /// Downloads through the production registry so the file passes the same
    /// checksum and lands in the same install folder the app reads.
    @MainActor
    private func installed(_ id: String, manifest: ModelManifest) async throws -> ModelEntry {
        let model = try #require(manifest.model(id: id))
        if LlamaTranslationEngine.installedModelPath(modelID: id, storageRoot: storageRoot) != nil {
            return model
        }
        print("T046 provision start id=\(id) bytes=\(model.bytes)")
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
            if LlamaTranslationEngine.installedModelPath(modelID: id, storageRoot: storageRoot) != nil {
                print("T046 provision done id=\(id)")
                return model
            }
        }
        throw LlamaRunnerError.modelMissing(id)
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

    /// Runs one GGUF engine over both directions and prints latency, memory and
    /// every translation. `ab` adds the plain-vs-extra-prompt pair.
    private func measureLlama(
        id: String,
        label: String,
        manifest: ModelManifest,
        corpus: Corpus,
        ab: Bool
    ) async throws {
        let model = try await installed(id, manifest: manifest)
        guard model.ramClass <= ModelRegistry.ramClass(for: ProcessInfo.processInfo.physicalMemory) else {
            print("T046 engine=\(label) verdict=SKIPPED model_ram_class=\(model.ramClass)")
            return
        }
        let engine = LlamaTranslationEngine(model: model, installed: try installedRow(for: model))

        let residentBefore = vmBytes().resident
        let report = try await engine.load()
        var peakResident = vmBytes().resident
        var peakDirty = vmBytes().dirty
        print(String(
            format: "T046 load engine=%@ seconds=%.2f model_bytes=%llu avail_at_load=%llu resident_at_load_mb=%llu",
            label, report.loadSeconds, report.modelBytes, report.availableBytesAtLoad,
            (peakResident - residentBefore) / 1_048_576
        ))

        var minimumAvailable = Int64(report.availableBytesAtLoad)
        for (direction, texts, language) in [
            ("uk-en", corpus.uk, "uk"),
            ("en-uk", corpus.en, "en"),
        ] {
            let (input, context) = sentences(texts, language: language)
            var perSentence: [Double] = []
            var failures = 0
            let directionStarted = Date()
            for (index, sentence) in input.enumerated() {
                if Task.isCancelled { throw CancellationError() }
                let started = Date()
                do {
                    let translated = try await engine.translate([sentence], context: context)
                    print(String(
                        format: "T046Q %@ %@ %02d %@",
                        label, direction, index + 1, translated[0]
                    ))
                } catch {
                    // A small model can answer with nothing; that is a result,
                    // not a reason to stop the bake-off.
                    failures += 1
                    print("T046Q \(label) \(direction) \(String(format: "%02d", index + 1)) ERROR \(error.localizedDescription)")
                }
                perSentence.append(Date().timeIntervalSince(started))
                minimumAvailable = min(minimumAvailable, Int64(os_proc_available_memory()))
                let vm = vmBytes()
                peakResident = max(peakResident, vm.resident)
                peakDirty = max(peakDirty, vm.dirty)
            }
            let warm = Array(perSentence.dropFirst())
            let warmMean = warm.reduce(0, +) / Double(max(warm.count, 1))
            print(String(
                format: "T046 engine=%@ dir=%@ cold=%.2f warm_mean=%.2f warm_max=%.2f failures=%d total=%.1f peak_resident_mb=%llu peak_dirty_mb=%llu",
                label, direction, perSentence[0], warmMean, warm.max() ?? 0, failures,
                Date().timeIntervalSince(directionStarted),
                (peakResident - residentBefore) / 1_048_576,
                peakDirty / 1_048_576
            ))

            if ab {
                try await extraPromptPair(
                    engine: engine,
                    sentences: input,
                    base: context,
                    direction: direction,
                    label: label
                )
            }
        }

        let unloadStarted = Date()
        engine.unload()
        let unloadSeconds = Date().timeIntervalSince(unloadStarted)
        let afterUnload = Int64(os_proc_available_memory())
        print(String(
            format: "T046 unload engine=%@ seconds=%.2f avail_after=%lld recovered_mb=%lld",
            label, unloadSeconds, afterUnload,
            (afterUnload - minimumAvailable) / 1_048_576
        ))
    }

    /// The same source with and without glossary/extraPrompt, so the doc can
    /// quote what the extra prompt actually changed.
    private func extraPromptPair(
        engine: LlamaTranslationEngine,
        sentences: [Sentence],
        base: TranslationContext,
        direction: String,
        label: String
    ) async throws {
        let probes = sentences.filter { $0.text.contains("тиша") || $0.text.contains("silence") }
        for probe in probes.prefix(2) {
            let plain = try await engine.translate([probe], context: base)
            var prompted = base
            prompted.glossary = ["тиша=stillness"]
            prompted.extraPrompt = "Translate тиша as stillness, never as silence."
            let changed = try await engine.translate([probe], context: prompted)
            print("T046AB engine=\(label) dir=\(direction) source=\(probe.text)")
            print("T046AB plain=\(plain[0])")
            print("T046AB prompted=\(changed[0])")
        }
    }

    @MainActor
    private func measureApple(corpus: Corpus) async throws {
        guard #available(iOS 18.0, *) else { return }
        let engine = AppleTranslationEngine()
        let host = AppleTranslationLiveHost(engine: engine)
        defer { host.close() }

        let status = await AppleTranslationEngine.availability(source: "uk", target: "en")
        print("T046 engine=apple avail_uk_en=\(status)")
        // `prepareTranslation()` waits for a system download prompt that has no
        // host in a test window; an uninstalled pair would hang the run.
        guard status == .installed else {
            print("T046 engine=apple verdict=SKIPPED needs_system_download status=\(status)")
            return
        }

        // One batch per direction: the engine's own design is one session per
        // batch, and a *new* language pair is what makes SwiftUI start the
        // next `.translationTask`. So "cold" is the first direction's batch
        // (session warm-up included) and "warm" is the second's per sentence.
        for (direction, texts, language) in [
            ("uk-en", corpus.uk, "uk"),
            ("en-uk", corpus.en, "en"),
        ] {
            let (input, context) = sentences(texts, language: language)
            let started = Date()
            let translated = try await engine.translate(input, context: context)
            let elapsed = Date().timeIntervalSince(started)
            for (index, text) in translated.enumerated() {
                print(String(format: "T046Q apple %@ %02d %@", direction, index + 1, text))
            }
            print(String(
                format: "T046 engine=apple dir=%@ batch=%.2fs per_sentence=%.2fs peak_footprint_mb=n/a",
                direction, elapsed, elapsed / Double(max(input.count, 1))
            ))
        }
    }

    @Test(.timeLimit(.minutes(30)))
    @MainActor
    func bakesOffEveryEngineOnTheFixedCorpus() async throws {
        let manifest = try manifest()
        let corpus = try corpus()
        let ramClass = ModelRegistry.ramClass(for: ProcessInfo.processInfo.physicalMemory)
        print("T046 device physical_memory=\(ProcessInfo.processInfo.physicalMemory) ram_class=\(ramClass)")
        print("T046 corpus sentences_en=\(corpus.en.count) sentences_uk=\(corpus.uk.count)")

        try await measureApple(corpus: corpus)
        try await measureLlama(
            id: "qwen3-1.7b-iq4xs",
            label: "qwen1.7b",
            manifest: manifest,
            corpus: corpus,
            ab: true
        )
        try await measureLlama(
            id: "qwen3-0.6b",
            label: "qwen0.6b",
            manifest: manifest,
            corpus: corpus,
            ab: false
        )

        // The quality tier is measured only where the manifest says it fits;
        // a 6 GB device must never load a 3.27 GB model to find that out.
        let model = try #require(manifest.model(id: "gemma-4-e2b-q4km"))
        let available = Int64(os_proc_available_memory())
        if model.ramClass > ramClass {
            print(String(
                format: "T046 gemma uk=NOT_RUN model_ram_class=%d device_ram_class=%d file_bytes=%llu avail_now_mb=%lld",
                model.ramClass, ramClass, model.bytes, available / 1_048_576
            ))
        } else {
            try await measureLlama(
                id: "gemma-4-e2b-q4km",
                label: "gemma4e2b",
                manifest: manifest,
                corpus: corpus,
                ab: true
            )
        }
    }
}
#endif
