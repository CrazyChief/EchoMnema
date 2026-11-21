import Foundation
import Testing
@testable import BookReader

@Suite("TTS engine contract")
struct TTSEngineContractTests {
    private let sentence = "The quick brown fox jumps over the lazy dog."

    @Test func loadIsIdempotent() async throws {
        let engine = FakeTTSEngine()
        var progress: [Double] = []

        try await engine.load { progress.append($0) }
        let firstLoad = progress
        try await engine.load { progress.append($0) }

        #expect(engine.isLoaded)
        #expect(progress == firstLoad)
        #expect(firstLoad.last == 1)
    }

    @Test func synthesizeBeforeLoadThrowsNotLoaded() async {
        let engine = FakeTTSEngine()

        await #expect(throws: TTSEngineError.notLoaded) {
            _ = try await engine.synthesize(
                sentence,
                voice: FakeTTSEngine.defaultVoiceID,
                rate: 1
            )
        }
    }

    @Test func unloadFreesTheModel() async throws {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        #expect(engine.isLoaded)
        #expect(engine.allocatedSampleCount > 0)

        engine.unload()

        #expect(!engine.isLoaded)
        #expect(engine.allocatedSampleCount == 0)
        await #expect(throws: TTSEngineError.notLoaded) {
            _ = try await engine.synthesize(
                sentence,
                voice: FakeTTSEngine.defaultVoiceID,
                rate: 1
            )
        }
    }

    @Test func synthesizeRejectsUnknownVoice() async throws {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }

        await #expect(throws: TTSEngineError.unknownVoice("missing")) {
            _ = try await engine.synthesize(sentence, voice: "missing", rate: 1)
        }
    }

    @Test func synthesisIsDeterministicAndProportionalToText() async throws {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }

        let short = try await engine.synthesize("Hi.", voice: FakeTTSEngine.defaultVoiceID, rate: 1)
        let long = try await engine.synthesize(sentence, voice: FakeTTSEngine.defaultVoiceID, rate: 1)
        let repeated = try await engine.synthesize(sentence, voice: FakeTTSEngine.defaultVoiceID, rate: 1)
        let fast = try await engine.synthesize(sentence, voice: FakeTTSEngine.defaultVoiceID, rate: 2)

        #expect(FakeTTSEngine.sampleRate == 24_000)
        #expect(!short.isEmpty)
        #expect(long.count > short.count)
        #expect(long == repeated)
        #expect(fast.count < long.count)
    }

    @Test func fakeVoicesExposeTheContractFields() {
        let voices = FakeTTSEngine().voices()

        #expect(Set(voices.map(\.language)).isSuperset(of: ["en", "uk"]))
        #expect(Set(voices.map(\.id)).count == voices.count)
        #expect(voices.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty })
    }

    @Test func narrationPipelineRunsHeadlessWithFakeEngine() async throws {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }

        let bookID = UUID()
        let chapter = "The lamp was still on. Nobody had come back. The house held its breath."
        let sentences = SentenceSegmenter.sentences(in: chapter)
        #expect(sentences.count == 3)

        var entries: [PlaybackTimeline.Entry] = []
        for (index, sentence) in sentences.enumerated() {
            let samples = try await engine.synthesize(
                sentence,
                voice: FakeTTSEngine.defaultVoiceID,
                rate: 1
            )
            entries.append(
                PlaybackTimeline.Entry(
                    sentence: SentenceID(bookID: bookID, chapter: 0, index: index),
                    duration: Double(samples.count) / FakeTTSEngine.sampleRate
                )
            )
        }

        var timeline = PlaybackTimeline(entries: entries)
        let highlight = HighlightController()
        var changed: [SentenceID] = []
        var time: TimeInterval = 0
        while time < timeline.duration {
            for sentence in timeline.advance(to: time) {
                highlight.sentenceChanged(sentence)
                changed.append(sentence)
            }
            time += 0.05
        }

        #expect(changed.map(\.index) == Array(0..<sentences.count))
        #expect(highlight.activeSentence?.index == sentences.count - 1)
    }
}
