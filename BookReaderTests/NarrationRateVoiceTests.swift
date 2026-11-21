import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Narration rate and voice")
struct NarrationRateVoiceTests {
    private func makeDocument(bookID: UUID, sentenceCount: Int = 3, characters: Int = 40) -> BookDocument {
        BookDocument(chapters: [
            BookDocument.Chapter(
                index: 0,
                title: "Chapter 1",
                paragraphs: [
                    Paragraph(sentences: (0..<sentenceCount).map { index in
                        Sentence(
                            id: SentenceID(bookID: bookID, chapter: 0, index: index),
                            // Distinct content keeps each cache key distinct.
                            text: "\(index)" + String(repeating: "a", count: max(1, characters - 1))
                        )
                    })
                ]
            )
        ])
    }

    private func temporaryCache() -> (AudioCache, URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NarrationRateVoiceTests-\(UUID().uuidString)", isDirectory: true)
        return (AudioCache(root: root), root)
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

    private func append(
        _ buffer: AVAudioPCMBuffer,
        to samples: inout [Float]
    ) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }

    @Test func rateChangeKeepsInFlightBuffersAndUsesTheNewRateAfterwards() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID)
        let sentences = document.chapters[0].paragraphs[0].sentences
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let (cache, _) = temporaryCache()
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )
        coordinator.play()
        await waitUntil { graph.scheduledSentenceCount == 2 }
        let scheduledBefore = graph.scheduledSentenceCount

        coordinator.setRate(2)

        #expect(coordinator.rate == 2)
        #expect(coordinator.cursor == sentences[0].id)
        #expect(
            graph.scheduledSentenceCount == scheduledBefore,
            "a rate change must not tear down the buffer that is already playing"
        )

        var rendered: [Float] = []
        for _ in 0..<80 {
            try graph.renderOffline(frames: 2_400) { append($0, to: &rendered) }
            try await Task.sleep(for: .milliseconds(2))
        }
        await waitUntil { coordinator.cursor == nil }

        let newRateKey = AudioCache.key(
            text: sentences[2].text,
            voiceID: FakeTTSEngine.defaultVoiceID,
            engineID: FakeTTSEngine.engineID,
            rate: 2
        )
        let newRateURL = await cache.fileURL(bookID: bookID, key: newRateKey)
        #expect(
            FileManager.default.fileExists(atPath: newRateURL.path),
            "sentences after the in-flight window must be synthesised at the new rate"
        )
        let oldRateKey = AudioCache.key(
            text: sentences[0].text,
            voiceID: FakeTTSEngine.defaultVoiceID,
            engineID: FakeTTSEngine.engineID,
            rate: 1
        )
        let oldRateURL = await cache.fileURL(bookID: bookID, key: oldRateKey)
        #expect(FileManager.default.fileExists(atPath: oldRateURL.path))
        print(
            "T037_RATE in_flight=\(scheduledBefore) new_rate=2 "
                + "new_key=\(newRateKey.prefix(12)) old_key=\(oldRateKey.prefix(12))"
        )
    }

    @Test func rateChangeReplacesTheQueuedNextAtTheImmediateBoundary() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, sentenceCount: 2, characters: 20)
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let (cache, root) = temporaryCache()
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )
        coordinator.play()
        await waitUntil { graph.scheduledSentenceCount == 2 }
        #expect(graph.scheduledSentenceCount == 2, "both old-rate buffers must be in flight")
        let sentences = document.chapters[0].paragraphs[0].sentences
        let nextAtNewRate = Self.cachePath(
            root,
            bookID: bookID,
            text: sentences[1].text,
            voiceID: FakeTTSEngine.defaultVoiceID,
            rate: 2
        )

        coordinator.setRate(2)
        #expect(coordinator.rate == 2)
        // The graph is offline and paused between renders, so the replacement can
        // finish synthesising before the first boundary is allowed to fire.
        try await Task.sleep(for: .milliseconds(200))
        #expect(
            FileManager.default.fileExists(atPath: nextAtNewRate),
            "the successor must be synthesised at 2× before the boundary"
        )

        var frames = 0
        for _ in 0..<400 {
            try graph.renderOffline(frames: 240) { frames += Int($0.frameLength) }
            try await Task.sleep(for: .milliseconds(2))
            if coordinator.cursor == nil { break }
        }
        let seconds = Double(frames) / TTSAudioFormat.sampleRate
        print("T037_REPLACE next_at_new_rate_total=\(String(format: "%.3f", seconds))s expected=1.500s")
        #expect(
            abs(seconds - 1.5) < 0.15,
            "the sentence after the current one must play at 2× (1.0 s + 0.5 s), not the queued 1× buffer"
        )
    }

    @Test func highlightTracksTheAudibleBufferAtBothRateExtremes() async throws {
        for rate: Float in [0.5, 2] {
            let bookID = UUID()
            let document = makeDocument(bookID: bookID, sentenceCount: 2, characters: 20)
            let engine = FakeTTSEngine()
            try await engine.load { _ in }
            let (cache, _) = temporaryCache()
            let graph = AudioGraph(output: .offline)
            let coordinator = PlaybackCoordinator(
                document: document,
                queue: SynthesisQueue(engine: engine, cache: cache),
                graph: graph,
                voice: FakeTTSEngine.defaultVoiceID,
                rate: rate
            )
            coordinator.play()
            await waitUntil { coordinator.state == .playing }

            var frames = 0
            var last = coordinator.cursor
            var firstBoundary: Int?
            for _ in 0..<400 {
                try graph.renderOffline(frames: 240) { buffer in
                    frames += Int(buffer.frameLength)
                }
                try await Task.sleep(for: .milliseconds(2))
                if coordinator.cursor != last {
                    if firstBoundary == nil { firstBoundary = frames }
                    last = coordinator.cursor
                }
                if coordinator.cursor == nil { break }
            }

            let expected = Int((1.0 / Double(rate) * 24_000).rounded())
            let observed = try #require(firstBoundary)
            print("T037_HIGHLIGHT rate=\(rate) first_boundary_frames=\(observed) expected=\(expected)")
            #expect(abs(observed - expected) < 2_400, "highlight must move when the audible buffer ends")
            #expect(coordinator.cursor == nil, "both sentences must finish at \(rate)×")
        }
    }

    @Test func voiceSwitchResynthesisesFromTheCurrentSentenceOnwards() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID)
        let sentences = document.chapters[0].paragraphs[0].sentences
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let (cache, root) = temporaryCache()
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )

        coordinator.seek(to: sentences[1].id)
        await waitUntil {
            FileManager.default.fileExists(
                atPath: Self.cachePath(
                    root,
                    bookID: bookID,
                    text: sentences[1].text,
                    voiceID: FakeTTSEngine.defaultVoiceID
                )
            )
        }

        coordinator.setVoice("fake-uk")

        #expect(coordinator.voice == "fake-uk")
        #expect(coordinator.cursor == sentences[1].id, "a voice change must not restart the chapter")
        await waitUntil {
            FileManager.default.fileExists(
                atPath: Self.cachePath(root, bookID: bookID, text: sentences[1].text, voiceID: "fake-uk")
            )
        }
        let firstSentenceURL = Self.cachePath(
            root,
            bookID: bookID,
            text: sentences[0].text,
            voiceID: "fake-uk"
        )
        #expect(
            !FileManager.default.fileExists(atPath: firstSentenceURL),
            "synthesis resumes at the current sentence, not at sentence zero"
        )
        print(
            "T037_VOICE cursor=\(coordinator.cursor?.index ?? -1) "
                + "voice=\(coordinator.voice) first_sentence_resynthesised="
                + "\(FileManager.default.fileExists(atPath: firstSentenceURL))"
        )
    }

    private static func cachePath(
        _ root: URL,
        bookID: UUID,
        text: String,
        voiceID: String,
        rate: Float = 1
    ) -> String {
        let key = AudioCache.key(
            text: text,
            voiceID: voiceID,
            engineID: FakeTTSEngine.engineID,
            rate: rate
        )
        return root.appendingPathComponent(bookID.uuidString, isDirectory: true)
            .appendingPathComponent("\(key).wav", isDirectory: false)
            .path
    }

    @Test func controllerPersistsRateAndVoicePerBook() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NarrationRateVoiceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let container = try ModelContainer.app(url: root.appendingPathComponent("library.store"))
        let context = ModelContext(container)
        let book = Book(
            title: "Rate and Voice",
            format: "txt",
            sourcePath: root.appendingPathComponent("source.txt").path,
            sourceLanguage: "en"
        )
        context.insert(book)
        try context.save()

        let document = makeDocument(bookID: book.id)
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(
                engine: engine,
                cache: AudioCache(root: root.appendingPathComponent("audio", isDirectory: true))
            ),
            graph: AudioGraph(output: .offline),
            voice: FakeTTSEngine.defaultVoiceID
        )
        let controller = NowPlayingController(configuresSystemIntegration: false)
        controller.adopt(
            coordinator: coordinator,
            book: book,
            document: document,
            context: context,
            voiceName: "Fake English",
            voices: engine.voices(),
            engineName: "Fake"
        )

        controller.setRate(1.5)

        #expect(controller.snapshot.rate == 1.5)
        #expect(book.settings?.speakingRate == 1.5)

        let ukrainian = try #require(engine.voices().first { $0.id == "fake-uk" })
        controller.setVoice(ukrainian)

        #expect(controller.snapshot.voiceName == "Fake Ukrainian")
        #expect(book.settings?.voiceID == "fake-uk")
        #expect(coordinator.voice == "fake-uk")
        #expect(book.settings?.speakingRate == 1.5, "voice changes keep the book's rate")

        controller.setRate(2)
        #expect(book.settings?.speakingRate == 2)
        #expect(controller.snapshot.rate == 2)
    }

    @Test func voiceCatalogGroupsByEngineThenLanguageAndFlagsMismatches() {
        let english = Voice(id: "en-lessac", name: "Lessac", language: "en", gender: .female)
        let ukrainian = Voice(id: "uk-lada", name: "Lada", language: "uk", gender: .female)
        let groups = VoiceCatalog.groups(engine: "Piper", voices: [ukrainian, english])

        #expect(groups.map(\.engine) == ["Piper"])
        #expect(groups.first?.languages.map(\.language) == ["en", "uk"])
        #expect(groups.first?.languages.first?.voices == [english])
        #expect(VoiceCatalog.isLanguageMismatch(voiceLanguage: "uk", bookLanguage: "en"))
        #expect(!VoiceCatalog.isLanguageMismatch(voiceLanguage: "en", bookLanguage: "en"))
        #expect(!VoiceCatalog.isLanguageMismatch(voiceLanguage: "uk", bookLanguage: "uk"))
        #expect(!VoiceCatalog.isLanguageMismatch(voiceLanguage: "en", bookLanguage: "und"))
    }
}
