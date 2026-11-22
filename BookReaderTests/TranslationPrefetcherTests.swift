import Foundation
import Testing
@testable import BookReader

/// Records every engine call. Latency is real time so ordering is observable
/// without the scheduler skipping ahead.
private actor Recorder {
    private(set) var calls: [[String]] = []
    private(set) var contexts: [TranslationContext] = []
    private var counts: [String: Int] = [:]

    func record(_ sentences: [Sentence], _ context: TranslationContext) {
        calls.append(sentences.map(\.text))
        contexts.append(context)
        for sentence in sentences {
            counts[sentence.text, default: 0] += 1
        }
    }

    func count(_ text: String) -> Int { counts[text] ?? 0 }
    var total: Int { counts.values.reduce(0, +) }
}

/// Prompt-capable engine: one sentence per call, like Qwen3.
private actor PromptEngine: TranslationEngine {
    nonisolated static let engineID = "prompt"
    nonisolated static let maxContextSentences = 3

    let recorder = Recorder()
    private let latency: UInt64

    init(latencyNanoseconds: UInt64 = 0) {
        latency = latencyNanoseconds
    }

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        await recorder.record(sentences, context)
        if latency > 0 {
            try await Task.sleep(nanoseconds: latency)
        }
        return sentences.map { "t:\($0.text)" }
    }

    func snapshot() async -> (calls: [[String]], contexts: [TranslationContext], total: Int) {
        (await recorder.calls, await recorder.contexts, await recorder.total)
    }

    func count(_ text: String) async -> Int {
        await recorder.count(text)
    }
}

/// Array engine: no prompt support, like Apple Translation.
private actor BatchEngine: TranslationEngine {
    nonisolated static let engineID = "batch"
    nonisolated static let maxContextSentences = 0

    let recorder = Recorder()

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        await recorder.record(sentences, context)
        return sentences.map { "t:\($0.text)" }
    }

    func snapshot() async -> (calls: [[String]], contexts: [TranslationContext], total: Int) {
        (await recorder.calls, await recorder.contexts, await recorder.total)
    }
}

/// Holds the first translation until the test releases it.
private actor GatedEngine: TranslationEngine {
    nonisolated static let engineID = "gated"
    nonisolated static let maxContextSentences = 3

    let recorder = Recorder()
    private var gate: CheckedContinuation<Void, Never>?
    private var released = false

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        await recorder.record(sentences, context)
        if !released {
            await withCheckedContinuation { gate = $0 }
        }
        return sentences.map { "t:\($0.text)" }
    }

    func release() {
        released = true
        gate?.resume()
        gate = nil
    }

    func waitForCalls(_ expected: Int) async {
        while await recorder.calls.count < expected {
            await Task.yield()
        }
    }

    func snapshot() async -> (calls: [[String]], total: Int) {
        (await recorder.calls, await recorder.total)
    }

    func count(_ text: String) async -> Int {
        await recorder.count(text)
    }
}

private actor Flag {
    private(set) var value = false
    func mark() { value = true }
}

@Suite("T042 translation prefetcher")
struct TranslationPrefetcherTests {
    private static let bookID = UUID()

    private var context: TranslationContext {
        TranslationContext(sourceLanguage: "uk", targetLanguage: "en")
    }

    private func makeSentences(_ count: Int) -> [Sentence] {
        (0..<count).map {
            Sentence(
                id: SentenceID(bookID: Self.bookID, chapter: 1, index: $0),
                text: "s\($0)"
            )
        }
    }

    private func id(_ index: Int) -> SentenceID {
        SentenceID(bookID: Self.bookID, chapter: 1, index: index)
    }

    @Test func singleWorkerDrainsNearestFirst() async throws {
        let engine = PromptEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        let window = makeSentences(40)

        await prefetcher.start(window, at: id(0), context: context)
        for index in 0..<13 {
            let text = try await prefetcher.awaitNext(id(index))
            #expect(text == "t:s\(index)")
        }

        let calls = await engine.snapshot().calls
        #expect(Array(calls.prefix(13)) == (0..<13).map { ["s\($0)"] })

        let total = await engine.snapshot().total
        print("T042 order first_13=0...12 engine_calls=\(total)")
    }

    @Test func awaitNextSuspendsAtTheLowWaterMark() async throws {
        let engine = GatedEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(20), at: id(0), context: context)

        let flag = Flag()
        let waiter = Task {
            let text = try await prefetcher.awaitNext(id(0))
            await flag.mark()
            return text
        }
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(await flag.value == false)
        #expect(await prefetcher.readyAhead(id(0)) == 0)
        #expect(await prefetcher.needsMorePreparation(id(0)))
        #expect(await prefetcher.lowWaterMark == 2)

        await engine.release()
        let delivered = try await waiter.value
        #expect(delivered == "t:s0")

        for index in 1...3 {
            _ = try await prefetcher.awaitNext(id(index))
        }
        #expect(await prefetcher.readyAhead(id(0)) >= 2)
        #expect(await prefetcher.needsMorePreparation(id(0)) == false)
        print("T042 low-water suspended_before_release=true ready_after>=2")
    }

    @Test func movingTheCursorServesTheNearestSentenceBeforeQueuedOnes() async throws {
        let engine = GatedEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(30), at: id(0), context: context)
        await engine.waitForCalls(1)

        // A seek inside the window while s0 is stalled.
        await prefetcher.ensureWindow(id(5))
        await engine.release()
        await engine.waitForCalls(2)

        let calls = await engine.snapshot().calls
        #expect(calls[1] == ["s5"])
        let text = try await prefetcher.awaitNext(id(5))
        #expect(text == "t:s5")
        #expect(await prefetcher.translation(for: id(1)) == nil)
        print("T042 starvation first_stalled=s0 next_translated=s5 skipped=1...4")
    }

    @Test func seekToChapterEndDoesNotTranslateTheChapter() async throws {
        let engine = PromptEngine(latencyNanoseconds: 100_000_000)
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(100), at: id(0), context: context)
        let generation = await prefetcher.generation

        await prefetcher.seek(to: id(95))
        let text = try await prefetcher.awaitNext(id(95))
        #expect(text == "t:s95")
        try await Task.sleep(nanoseconds: 300_000_000)

        let calls = await engine.snapshot().calls
        let translated = calls.flatMap { $0 }
        #expect(await prefetcher.generation == generation + 1)
        #expect(translated.count <= 13)
        #expect(Set(translated).isSubset(of: Set(["s0"] + (95...99).map { "s\($0)" })))
        print("T042 seek chapter=100 cursor=95 engine_calls=\(translated.count) texts=\(translated)")
    }

    @Test func noDuplicateTranslationWhileOneIsInFlight() async throws {
        let engine = GatedEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(20), at: id(0), context: context)
        await engine.waitForCalls(1)

        await prefetcher.ensureWindow(id(0))
        await prefetcher.ensureWindow(id(0))
        let waiter = Task { try await prefetcher.awaitNext(id(0)) }
        try await Task.sleep(nanoseconds: 50_000_000)

        #expect(await engine.count("s0") == 1)
        await engine.release()
        let delivered = try await waiter.value
        #expect(delivered == "t:s0")
        #expect(await engine.count("s0") == 1)
        print("T042 duplicate s0_calls=1 after_completion=1")
    }

    @Test func promptEngineGetsOneCallWithCursorRelativeContext() async throws {
        let engine = PromptEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(20), at: id(5), context: context)

        let text = try await prefetcher.awaitNext(id(5))
        #expect(text == "t:s5")
        let snapshot = await engine.snapshot()
        #expect(snapshot.calls.first == ["s5"])
        #expect(snapshot.contexts.first?.previousSentences == ["s2", "s3", "s4"])
        print("T042 prompt call=1 sentence=s5 previous=s2,s3,s4")
    }

    @Test func arrayEngineReceivesNearestBatches() async throws {
        let engine = BatchEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(20), at: id(0), context: context)

        for index in 0..<13 {
            let text = try await prefetcher.awaitNext(id(index))
            #expect(text == "t:s\(index)")
        }

        let calls = await engine.snapshot().calls
        #expect(Array(calls.prefix(2)) == [
            (0..<8).map { "s\($0)" },
            (8..<13).map { "s\($0)" },
        ])
        print("T042 batch first=0...7 second=8...12")
    }

    /// 300 ms per sentence, playback one sentence per second for 33 s. The
    /// 12-sentence lookahead absorbs the cold start; after that the reader
    /// never waits.
    @Test func threeHundredMillisecondEngineKeepsPlaybackFed() async throws {
        let engine = PromptEngine(latencyNanoseconds: 300_000_000)
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(50), at: id(0), context: context)

        _ = try await prefetcher.awaitNext(id(0))

        let clock = ContinuousClock()
        var maxWait = Duration.zero
        for index in 1..<34 {
            try await Task.sleep(nanoseconds: 1_000_000_000)
            let started = clock.now
            let text = try await prefetcher.awaitNext(id(index))
            #expect(text == "t:s\(index)")
            if index >= 13 {
                maxWait = max(maxWait, clock.now - started)
            }
        }

        let seconds = Double(maxWait.components.seconds)
            + Double(maxWait.components.attoseconds) / 1e18
        let total = await engine.snapshot().total
        print("T042 feed sentences=34 seconds=33 engine_calls=\(total) max_wait_after_warmup=\(String(format: "%.3f", seconds))s")
        #expect(seconds < 0.2)
    }

    @Test func chapterChangeDropsOldTranslations() async throws {
        let engine = PromptEngine()
        let prefetcher = TranslationPrefetcher(engine: engine)
        await prefetcher.start(makeSentences(20), at: id(0), context: context)
        _ = try await prefetcher.awaitNext(id(0))

        let chapterTwo = (0..<20).map {
            Sentence(
                id: SentenceID(bookID: Self.bookID, chapter: 2, index: $0),
                text: "c2s\($0)"
            )
        }
        let second = SentenceID(bookID: Self.bookID, chapter: 2, index: 0)
        await prefetcher.start(chapterTwo, at: second, context: context)

        #expect(await prefetcher.translation(for: id(0)) == nil)
        let text = try await prefetcher.awaitNext(second)
        #expect(text == "t:c2s0")
        print("T042 chapter old_translation=nil new_cursor_translated=true")
    }
}
