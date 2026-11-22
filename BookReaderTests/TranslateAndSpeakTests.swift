import AVFoundation
import Foundation
import Testing
@testable import BookReader

/// Array engine (Apple-shaped): translates a whole batch per call.
private actor LatencyTranslationEngine: TranslationEngine {
    nonisolated static let engineID = "t045-batch"
    nonisolated static let maxContextSentences = 0

    private let latency: UInt64
    private var calls = 0

    init(latencyNanoseconds: UInt64) {
        latency = latencyNanoseconds
    }

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        calls += 1
        if latency > 0 { try await Task.sleep(nanoseconds: latency) }
        return sentences.map { "T:\($0.text)" }
    }

    func callCount() -> Int { calls }
}

/// Prompt engine (Qwen-shaped): one sentence per call, with an optional gate so
/// a test can starve the pipeline at a known sentence.
private actor SteppedTranslationEngine: TranslationEngine {
    nonisolated static let engineID = "t045-stepped"
    nonisolated static let maxContextSentences = 3

    private var calls: [String] = []
    private var held: Set<String> = []
    private var released: Set<String> = []
    private var gates: [String: CheckedContinuation<Void, Never>] = [:]

    func hold(_ text: String) { held.insert(text) }

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        calls.append(contentsOf: sentences.map(\.text))
        for sentence in sentences where held.contains(sentence.text) && !released.contains(sentence.text) {
            await withCheckedContinuation { gates[sentence.text] = $0 }
        }
        return sentences.map { "T:\($0.text)" }
    }

    func release(_ text: String) {
        released.insert(text)
        gates.removeValue(forKey: text)?.resume()
    }

    func callCount() -> Int { calls.count }
    func saw(_ text: String) -> Bool { calls.contains(text) }
}

@MainActor
@Suite("T045 translate and speak")
struct TranslateAndSpeakTests {
    private func makeDocument(
        bookID: UUID,
        chapterSentenceCounts: [Int],
        characters: Int = 40
    ) -> BookDocument {
        BookDocument(chapters: chapterSentenceCounts.enumerated().map { chapter, count in
            let text = String(repeating: "a", count: characters)
            return BookDocument.Chapter(
                index: chapter,
                title: "Chapter \(chapter + 1)",
                paragraphs: [
                    Paragraph(sentences: (0..<count).map { index in
                        Sentence(
                            id: SentenceID(bookID: bookID, chapter: chapter, index: index),
                            text: "\(chapter)-\(index)-\(text)"
                        )
                    })
                ]
            )
        })
    }

    private func makeCache() -> AudioCache {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TranslateAndSpeakTests-\(UUID().uuidString)", isDirectory: true)
        return AudioCache(root: root)
    }

    private func contexts(_ document: BookDocument) -> [Int: TranslationContext] {
        Dictionary(uniqueKeysWithValues: document.chapters.map { chapter in
            (
                chapter.index,
                TranslationContext(
                    sourceLanguage: "uk",
                    targetLanguage: "en",
                    chapterTitle: chapter.title
                )
            )
        })
    }

    private func waitUntil(
        timeout: TimeInterval = 8,
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 2_000_000)
        }
    }

    @Test func tenMinuteTranslatedSessionPlaysWithoutStalls() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [120], characters: 100)
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let translation = LatencyTranslationEngine(latencyNanoseconds: 0)
        let prefetcher = TranslationPrefetcher(engine: translation)
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: makeCache()),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID,
            prefetcher: prefetcher,
            narrationMode: .translatedNarration,
            translationContexts: contexts(document)
        )

        coordinator.play()
        await waitUntil(timeout: 10) { coordinator.state == .playing }

        let warmup = Int(TTSAudioFormat.sampleRate * 30)
        var rendered = 0
        var longestGapAfterWarmup = 0
        var currentGap = 0
        for _ in 0..<8_000 {
            try graph.renderOffline(frames: 4_096) { buffer in
                rendered += Int(buffer.frameLength)
                guard let channel = buffer.floatChannelData?[0] else { return }
                for index in 0..<Int(buffer.frameLength) {
                    if channel[index] == 0 {
                        let position = rendered - Int(buffer.frameLength) + index
                        guard position >= warmup else { continue }
                        currentGap += 1
                        longestGapAfterWarmup = max(longestGapAfterWarmup, currentGap)
                    } else {
                        currentGap = 0
                    }
                }
            }
            try await Task.sleep(nanoseconds: 8_000_000)
            if coordinator.cursor == nil, coordinator.state == .idle { break }
        }

        let seconds = Double(rendered) / TTSAudioFormat.sampleRate
        print(
            "T045_10MIN sentences=120 audio=\(String(format: "%.1f", seconds))s "
                + "max_gap_after_30s=\(longestGapAfterWarmup) samples"
        )
        #expect(seconds >= 595, "the whole ten-minute window must render")
        // Manual rendering hands buffers over faster than a real player; the
        // residue is a fixed sub-100 ms handoff, never a translation stall.
        #expect(
            longestGapAfterWarmup <= 12_000,
            "after the first 30 s translation must stay ahead: gap=\(longestGapAfterWarmup) samples"
        )
        #expect(coordinator.cursor == nil, "the session must reach the last sentence")
    }

    @Test func seekToChapterFiveStartsAudioInUnderSixSeconds() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: Array(repeating: 20, count: 8))
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let translation = LatencyTranslationEngine(latencyNanoseconds: 300_000_000)
        let prefetcher = TranslationPrefetcher(engine: translation)
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: makeCache()),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID,
            prefetcher: prefetcher,
            narrationMode: .translatedNarration,
            translationContexts: contexts(document)
        )

        let target = SentenceID(bookID: bookID, chapter: 4, index: 0)
        let started = Date()
        coordinator.seek(to: target)
        coordinator.play()
        await waitUntil(timeout: 6) { graph.scheduledSentenceCount > 0 }
        let elapsed = Date().timeIntervalSince(started)

        print(
            "T045_SEEK chapter=5 first_audio=\(String(format: "%.2f", elapsed))s "
                + "cursor=\(coordinator.cursor?.chapter ?? -1)"
        )
        #expect(graph.scheduledSentenceCount > 0, "first audio must be queued")
        #expect(elapsed < 6, "cold chapter seek must start audio under six seconds")
        #expect(coordinator.cursor?.chapter == 4)
    }

    @Test func translationStallPausesInsteadOfSwitchingLanguage() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [3], characters: 20)
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let translation = SteppedTranslationEngine()
        let third = document.chapters[0].paragraphs[0].sentences[2]
        await translation.hold(third.text)
        let prefetcher = TranslationPrefetcher(engine: translation)
        let graph = AudioGraph(output: .offline)
        let cache = makeCache()
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID,
            prefetcher: prefetcher,
            narrationMode: .translatedNarration,
            translationContexts: contexts(document)
        )

        coordinator.play()
        await waitUntil { coordinator.state == .playing }
        for _ in 0..<140 {
            try graph.renderOffline(frames: 2_400) { _ in }
            try await Task.sleep(nanoseconds: 1_000_000)
            if coordinator.isTranslating { break }
        }

        print(
            "T045_STALL translating=\(coordinator.isTranslating) "
                + "state=\(coordinator.state) cursor=\(coordinator.cursor?.index ?? -1) "
                + "scheduled=\(graph.scheduledSentenceCount)"
        )
        #expect(coordinator.isTranslating, "a starved translation must be visible as translating")
        #expect(coordinator.state == .paused, "playback pauses instead of switching language")
        #expect(coordinator.cursor?.index == 1, "the cursor stays on the sentence already spoken")
        #expect(graph.scheduledSentenceCount == 0, "the graph must not fall back to source audio")

        let sourceKey = AudioCache.key(
            text: third.text,
            voiceID: FakeTTSEngine.defaultVoiceID,
            engineID: FakeTTSEngine.engineID,
            rate: 1
        )
        let sourceURL = await cache.fileURL(bookID: bookID, key: sourceKey)
        #expect(
            !FileManager.default.fileExists(atPath: sourceURL.path),
            "the source-language buffer must never be synthesised in translated mode"
        )

        await translation.release(third.text)
        await waitUntil { coordinator.state == .playing }
        let translatedKey = AudioCache.key(
            text: "T:\(third.text)",
            voiceID: FakeTTSEngine.defaultVoiceID,
            engineID: FakeTTSEngine.engineID,
            rate: 1
        )
        let translatedURL = await cache.fileURL(bookID: bookID, key: translatedKey)
        print(
            "T045_RESUME translating=\(coordinator.isTranslating) "
                + "state=\(coordinator.state) translated_audio="
                + "\(FileManager.default.fileExists(atPath: translatedURL.path))"
        )
        #expect(coordinator.state == .playing, "releasing translation resumes the same stream")
        #expect(!coordinator.isTranslating)
        #expect(
            FileManager.default.fileExists(atPath: translatedURL.path),
            "the released sentence must speak its translation"
        )
    }

    @Test func togglingTranslationOffContinuesTheSameSentenceInSource() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [3], characters: 20)
        let sentences = document.chapters[0].paragraphs[0].sentences
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let translation = LatencyTranslationEngine(latencyNanoseconds: 0)
        let prefetcher = TranslationPrefetcher(engine: translation)
        let graph = AudioGraph(output: .offline)
        let cache = makeCache()
        let contexts = contexts(document)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID,
            prefetcher: prefetcher,
            narrationMode: .translatedNarration,
            translationContexts: contexts
        )

        coordinator.play()
        await waitUntil { coordinator.state == .playing }
        for _ in 0..<40 {
            try graph.renderOffline(frames: 2_400) { _ in }
            try await Task.sleep(nanoseconds: 1_000_000)
            if coordinator.cursor?.index == 1 { break }
        }
        let current = try #require(coordinator.cursor)
        #expect(current.index == 1, "the test needs the second sentence playing")

        coordinator.setNarrationMode(.narration, prefetcher: prefetcher, contexts: contexts)
        #expect(coordinator.cursor == current, "turning translation off keeps the same sentence")
        #expect(coordinator.narrationMode == .narration)

        let sourceKey = AudioCache.key(
            text: sentences[current.index].text,
            voiceID: FakeTTSEngine.defaultVoiceID,
            engineID: FakeTTSEngine.engineID,
            rate: 1
        )
        let sourceURL = await cache.fileURL(bookID: bookID, key: sourceKey)
        await waitUntil {
            FileManager.default.fileExists(atPath: sourceURL.path)
        }
        print(
            "T045_TOGGLE_OFF cursor=\(current.index) mode=\(coordinator.narrationMode) "
                + "source_audio=\(FileManager.default.fileExists(atPath: sourceURL.path))"
        )
        #expect(
            FileManager.default.fileExists(atPath: sourceURL.path),
            "the same sentence must be synthesised from its source text"
        )
    }
}
