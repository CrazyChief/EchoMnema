import AVFoundation
import Foundation
import Testing
@testable import BookReader

@MainActor
@Suite("Playback coordinator")
struct PlaybackCoordinatorTests {
    private func makeDocument(
        bookID: UUID,
        chapterSentenceCounts: [Int],
        characters: Int = 40
    ) -> BookDocument {
        BookDocument(chapters: chapterSentenceCounts.enumerated().map { chapter, count in
            BookDocument.Chapter(
                index: chapter,
                title: "Chapter \(chapter)",
                paragraphs: [
                    Paragraph(
                        sentences: (0..<count).map { index in
                            Sentence(
                                id: SentenceID(bookID: bookID, chapter: chapter, index: index),
                                text: String(repeating: "a", count: characters)
                            )
                        }
                    )
                ]
            )
        })
    }

    private func makeCoordinator(
        document: BookDocument,
        graph: AudioGraph
    ) async throws -> PlaybackCoordinator {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PlaybackCoordinatorTests-\(UUID().uuidString)", isDirectory: true)
        return PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: AudioCache(root: root)),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )
    }

    private func waitUntil(
        timeout: TimeInterval = 3,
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

    @Test func nextAndPreviousMoveExactlyOneSentence() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [3])
        let coordinator = try await makeCoordinator(
            document: document,
            graph: AudioGraph(output: .offline)
        )
        let sentences = (0..<3).map { SentenceID(bookID: bookID, chapter: 0, index: $0) }

        #expect(coordinator.cursor == sentences[0])

        coordinator.nextSentence()
        #expect(coordinator.cursor == sentences[1])

        coordinator.nextSentence()
        #expect(coordinator.cursor == sentences[2])

        coordinator.nextSentence()
        #expect(coordinator.cursor == sentences[2], "the last sentence must not wrap")

        coordinator.previousSentence()
        #expect(coordinator.cursor == sentences[1])
        #expect(coordinator.cursor?.index == 1)
    }

    @Test func chapterTransportLandsOnTheFirstSentence() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [2, 2, 2])
        let coordinator = try await makeCoordinator(
            document: document,
            graph: AudioGraph(output: .offline)
        )

        coordinator.nextChapter()
        #expect(coordinator.cursor == SentenceID(bookID: bookID, chapter: 1, index: 0))

        coordinator.nextChapter()
        #expect(coordinator.cursor == SentenceID(bookID: bookID, chapter: 2, index: 0))

        coordinator.nextChapter()
        #expect(coordinator.cursor == SentenceID(bookID: bookID, chapter: 2, index: 0))

        coordinator.previousChapter()
        #expect(coordinator.cursor == SentenceID(bookID: bookID, chapter: 1, index: 0))

        coordinator.previousChapter()
        #expect(coordinator.cursor == SentenceID(bookID: bookID, chapter: 0, index: 0))

        coordinator.previousChapter()
        #expect(coordinator.cursor == SentenceID(bookID: bookID, chapter: 0, index: 0))
    }

    @Test func pauseThenResumeKeepsTheScheduledBuffer() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [1])
        let graph = AudioGraph(output: .offline)
        let coordinator = try await makeCoordinator(document: document, graph: graph)

        coordinator.play()
        await waitUntil { coordinator.state == .playing }
        #expect(coordinator.state == .playing)
        #expect(graph.isEngineRunning)

        var beforePause: [Float] = []
        try graph.renderOffline(frames: 6_000) { buffer in
            append(buffer, to: &beforePause)
        }
        #expect(beforePause.contains { $0 != 0 })

        coordinator.pause()
        #expect(coordinator.state == .paused)
        #expect(graph.isEngineRunning)
        #expect(graph.scheduledSentenceCount == 1, "pause must not drop the scheduled audio")

        coordinator.play()
        #expect(coordinator.state == .playing, "resume is paused -> playing, never a loading state")

        var afterResume: [Float] = []
        try graph.renderOffline(frames: 6_000) { buffer in
            append(buffer, to: &afterResume)
        }
        #expect(afterResume.contains { $0 != 0 }, "the kept buffer must still render after resume")
    }

    @Test func audiblePlaybackAdvancesTheCursorAtEachBoundary() async throws {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)

        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [2], characters: 8)
        let coordinator = try await makeCoordinator(
            document: document,
            graph: AudioGraph(output: .realtime)
        )

        coordinator.play()
        await waitUntil { coordinator.state == .playing }
        await waitUntil { coordinator.cursor?.index == 1 }
        #expect(coordinator.cursor?.index == 1, "the first dataPlayedBack boundary advances one sentence")

        await waitUntil { coordinator.cursor == nil }
        #expect(coordinator.cursor == nil, "the last dataPlayedBack boundary finishes the window")
        #expect(coordinator.state == .idle)
    }

    @Test func seekWithinSentenceStartsAtTheRequestedOffset() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [1])
        let graph = AudioGraph(output: .offline)
        let coordinator = try await makeCoordinator(document: document, graph: graph)

        coordinator.play()
        await waitUntil { graph.scheduledSentenceCount > 0 }

        // The fake engine gives each 40-character sentence exactly two seconds.
        coordinator.seek(within: 1.5)
        await waitUntil { coordinator.state == .playing }

        var rendered: [Float] = []
        try graph.renderOffline(frames: 24_000) { buffer in
            append(buffer, to: &rendered)
        }
        let first = try #require(rendered.firstIndex(where: { $0 != 0 }))
        let last = try #require(rendered.lastIndex(where: { $0 != 0 }))
        let seconds = Double(last - first + 1) / TTSAudioFormat.sampleRate
        print("T035_SEEK remaining=\(String(format: "%.3f", seconds))s")
        #expect(abs(seconds - 0.5) < 0.05, "seek to 1.5 s must leave 0.5 s of a 2 s sentence")
        #expect(abs(seconds - 0.5) < 0.05, "seek to 1.5 s must leave 0.5 s of a 2 s sentence")
    }

    @Test func boundariesKeepTheNextSentenceScheduled() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, chapterSentenceCounts: [3])
        let graph = AudioGraph(output: .offline)
        let coordinator = try await makeCoordinator(document: document, graph: graph)

        coordinator.play()
        await waitUntil { graph.scheduledSentenceCount == 2 }

        var rendered: [Float] = []
        for _ in 0..<70 {
            try graph.renderOffline(frames: 2_400) { buffer in
                append(buffer, to: &rendered)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        await waitUntil { coordinator.cursor == nil }

        let first = try #require(rendered.firstIndex(where: { $0 != 0 }))
        let last = try #require(rendered.lastIndex(where: { $0 != 0 }))
        let audio = rendered[first...last]
        let seconds = Double(audio.count) / TTSAudioFormat.sampleRate
        print("T035_BOUNDARIES audio=\(String(format: "%.3f", seconds))s span=\(first)...\(last)")
        #expect(abs(seconds - 6.0) < 0.2)

        var longest = 0
        var current = 0
        for sample in audio {
            if sample == 0 {
                current += 1
                longest = max(longest, current)
            } else {
                current = 0
            }
        }
        // The fake voice's sine starts each sentence on a zero sample; one
        // sample (0.04 ms) is not a gap. A scheduling hole would be far longer.
        #expect(longest <= 1, "no silence may appear between the three sentences")
        #expect(coordinator.cursor == nil)

        let recording = try AudioEvidence.write(audio, name: "t035-boundaries.wav")
        print("T035_BOUNDARIES_WAV \(recording.path)")
    }
}
