import Foundation
import Testing
@testable import BookReader

/// Answers with nothing, the way Qwen3-1.7B does on some en → uk sentences.
private actor EmptyAnswerEngine: TranslationEngine {
    nonisolated static let engineID = "empty"
    nonisolated static let maxContextSentences = 3

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        throw LlamaTranslationError.emptyResponse("Qwen3 1.7B")
    }
}

/// T046 measured one empty answer in twenty for Qwen3-1.7B en → uk. Before this
/// test existed, that single answer threw out of the pipeline and the coordinator
/// reset to idle — the session ended mid-sentence with silence.
@Suite("Translated narration fallback")
struct NarrationFallbackTests {
    @Test func anEmptyTranslationSpeaksTheSourceInsteadOfEndingTheSession() async throws {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("T053-fallback-\(UUID().uuidString)", isDirectory: true)
        let prefetcher = TranslationPrefetcher(
            engine: EmptyAnswerEngine(),
            cache: nil,
            lookahead: 2,
            lowWater: 1
        )
        let pipeline = NarrationPipeline(
            queue: SynthesisQueue(engine: engine, cache: AudioCache(root: root)),
            prefetcher: prefetcher
        )
        let bookID = UUID()
        let sentences = (0..<3).map { index in
            Sentence(
                id: SentenceID(bookID: bookID, chapter: 0, index: index),
                text: "Source sentence number \(index)."
            )
        }
        await pipeline.load(
            sentences,
            at: 0,
            voice: FakeTTSEngine.defaultVoiceID,
            rate: 1,
            language: "en",
            mode: .translatedNarration,
            prefetcher: prefetcher,
            contexts: [0: TranslationContext(sourceLanguage: "en", targetLanguage: "uk")]
        )

        let audio = try await pipeline.step()

        let first = try #require(audio)
        #expect(first.sentence == sentences[0].id, "narration continues from the same cursor")
        // FakeTTSEngine: one character is 50 ms at rate 1, so the buffer length
        // proves the *source* text was spoken, not a translation.
        let expected = Double(sentences[0].text.count) * 0.05 * TTSAudioFormat.sampleRate
        #expect(abs(Double(first.samples.count) - expected) <= 1)
    }
}
