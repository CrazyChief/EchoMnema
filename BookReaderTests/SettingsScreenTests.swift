import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Settings screen")
struct SettingsScreenTests {
    private func temporaryDefaults() -> UserDefaults {
        let suite = "SettingsScreenTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func globalTranslationDefaultsYieldToPerBookOverrides() {
        let defaults = temporaryDefaults()
        defaults.set("apple", forKey: TranslationDefaults.engineKey)
        defaults.set("uk", forKey: TranslationDefaults.targetKey)
        defaults.set("Formal tone", forKey: TranslationDefaults.promptKey)

        #expect(TranslationDefaults.effectiveEngine(nil, defaults: defaults) == "apple")
        #expect(TranslationDefaults.effectivePrompt(nil, defaults: defaults) == "Formal tone")

        let override = BookSettings(
            translationEngine: "qwen3-0.6b",
            targetLanguage: "en",
            extraPrompt: ""
        )
        #expect(
            TranslationDefaults.effectiveEngine(override, defaults: defaults) == "qwen3-0.6b",
            "a book's engine wins over the global default"
        )
        #expect(
            TranslationDefaults.resolvedTarget(
                override.targetLanguage,
                sourceLanguage: "uk",
                options: ["en", "uk"],
                defaults: defaults
            ) == "en"
        )
        #expect(
            TranslationDefaults.effectivePrompt(override, defaults: defaults) == "",
            "an empty prompt is an explicit book choice, not an inherited one"
        )

        let explicitOff = BookSettings(translationEngine: TranslationDefaults.off)
        #expect(TranslationDefaults.effectiveEngine(explicitOff, defaults: defaults) == nil)

        let neverSet = BookSettings()
        #expect(TranslationDefaults.effectiveEngine(neverSet, defaults: defaults) == "apple")
        #expect(
            TranslationDefaults.resolvedTarget(
                nil,
                sourceLanguage: "uk",
                options: ["en", "uk"],
                defaults: defaults
            ) == "uk"
        )
    }

    @Test func storageSizesMatchTheFileSystem() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SettingsScreenTests-\(UUID().uuidString)", isDirectory: true)
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let nested = audio.appendingPathComponent("book", isDirectory: true)
        let translations = root.appendingPathComponent("Translations", isDirectory: true)
        let models = root.appendingPathComponent("Models", isDirectory: true)
        for directory in [nested, translations, models] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        let audioBytes = 2 * 1_000_000
        let translationBytes = 1_000_000
        let modelBytes = 3 * 1_000_000
        try Data(count: audioBytes).write(to: nested.appendingPathComponent("a.wav"))
        try Data(count: translationBytes).write(to: translations.appendingPathComponent("t.txt"))
        try Data(count: modelBytes).write(to: models.appendingPathComponent("m.onnx"))

        let measuredAudio = SettingsStorage.allocatedBytes(in: audio)
        let measuredTranslations = SettingsStorage.allocatedBytes(in: translations)
        let measuredModels = SettingsStorage.allocatedBytes(in: models)

        func withinFivePercent(_ measured: Int64, _ expected: Int) -> Bool {
            abs(Double(measured) - Double(expected)) / Double(expected) <= 0.05
        }
        #expect(withinFivePercent(measuredAudio, audioBytes))
        #expect(withinFivePercent(measuredTranslations, translationBytes))
        #expect(withinFivePercent(measuredModels, modelBytes))
    }

    @Test func purgingAudioWhilePlayingReSynthesisesTheNextSentence() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, sentenceCount: 8)
        let sentences = document.chapters[0].paragraphs[0].sentences
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SettingsScreenTests-Audio-\(UUID().uuidString)", isDirectory: true)
        let cache = AudioCache(root: root)
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )

        coordinator.play()
        await waitUntil { graph.scheduledSentenceCount == 2 }
        let before = await cache.totalBytes
        #expect(before > 0)

        await cache.purgeAll()
        let afterPurge = await cache.totalBytes
        #expect(afterPurge == 0)
        #expect(!FileManager.default.fileExists(atPath: root.path))

        var rendered = 0
        while coordinator.cursor != nil, rendered < 600 {
            try graph.renderOffline(frames: 2_400) { _ in }
            rendered += 1
            try await Task.sleep(for: .milliseconds(1))
        }

        #expect(coordinator.cursor == nil, "playback finished after the purge")
        let afterPlayback = await cache.totalBytes
        #expect(
            afterPlayback > 0,
            "the sentences after the purge were synthesised again"
        )
        let recreated = await cache.fileURL(
            bookID: bookID,
            key: AudioCache.key(
                text: sentences[7].text,
                voiceID: FakeTTSEngine.defaultVoiceID,
                engineID: FakeTTSEngine.engineID,
                rate: 1
            )
        )
        #expect(FileManager.default.fileExists(atPath: recreated.path))
    }

    @Test func purgingOneCacheLeavesTheOthersAndReportsZero() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SettingsScreenTests-Purge-\(UUID().uuidString)", isDirectory: true)
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let translations = root.appendingPathComponent("Translations", isDirectory: true)
        let models = root.appendingPathComponent("Models", isDirectory: true)
        for directory in [audio, translations, models] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        let audioFile = audio.appendingPathComponent("a.wav")
        let translationFile = translations.appendingPathComponent("t.txt")
        let modelFile = models.appendingPathComponent("m.onnx")
        try Data(count: 1_000).write(to: audioFile)
        try Data(count: 1_000).write(to: translationFile)
        try Data(count: 1_000).write(to: modelFile)

        let suite = "SettingsScreenTests-Purge-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defaults.set("supertonic-3", forKey: "models.active.tts")

        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        context.insert(InstalledModel(
            id: "supertonic-3",
            kind: "tts",
            version: "v1",
            localPath: modelFile.path,
            bytes: 1_000,
            sha256: "",
            ramClassGB: 6
        ))
        try context.save()

        let storage = SettingsStorage(
            audioRoot: audio,
            translationRoot: translations,
            modelRoot: models,
            defaults: defaults
        )
        await storage.purge(.audio, context: context)
        #expect(!FileManager.default.fileExists(atPath: audioFile.path))
        #expect(FileManager.default.fileExists(atPath: translationFile.path))
        #expect(FileManager.default.fileExists(atPath: modelFile.path))

        await storage.purge(.translations, context: context)
        #expect(!FileManager.default.fileExists(atPath: translationFile.path))
        #expect(FileManager.default.fileExists(atPath: modelFile.path))

        await storage.purge(.models, context: context)
        #expect(!FileManager.default.fileExists(atPath: models.path))
        let rows = try context.fetch(FetchDescriptor<InstalledModel>())
        #expect(rows.isEmpty)
        #expect(defaults.string(forKey: "models.active.tts") == nil)
        #expect(storage.usage == .init())
    }

    private func makeDocument(bookID: UUID, sentenceCount: Int) -> BookDocument {
        BookDocument(chapters: [
            BookDocument.Chapter(
                index: 0,
                title: "Chapter 1",
                paragraphs: [
                    Paragraph(sentences: (0..<sentenceCount).map { index in
                        Sentence(
                            id: SentenceID(bookID: bookID, chapter: 0, index: index),
                            text: String(repeating: "a", count: 20)
                        )
                    })
                ]
            )
        ])
    }

    private func waitUntil(
        timeout: TimeInterval = 5,
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}
