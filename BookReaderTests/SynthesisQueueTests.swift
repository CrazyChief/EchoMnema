import Foundation
import Testing
@testable import BookReader

private let testVoice = "test-voice"

private func makeSentences(_ count: Int) -> [Sentence] {
    let bookID = UUID()
    return (0..<count).map { index in
        Sentence(
            id: SentenceID(bookID: bookID, chapter: 0, index: index),
            text: "Sentence number \(index)."
        )
    }
}

private func temporaryCache(limitBytes: Int64 = AudioCache.defaultLimitBytes) -> AudioCache {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("SynthesisQueueTests-\(UUID().uuidString)", isDirectory: true)
    return AudioCache(root: root, limitBytes: limitBytes)
}

private func waitUntil(timeout: TimeInterval = 3, _ condition: @escaping () async -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if await condition() { return }
        try? await Task.sleep(nanoseconds: 2_000_000)
    }
}

/// Completes immediately; counts engine calls and can fail a fixed number of
/// times first.
private final class CountingEngine: TTSEngine {
    static let engineID = "counting"
    let requiresModelID = "counting"

    private let lock = NSLock()
    private var calls = 0
    private var failuresRemaining: Int

    init(failuresBeforeSuccess: Int = 0) {
        failuresRemaining = failuresBeforeSuccess
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return calls
    }

    func load(progress: (Double) -> Void) async throws {}
    func unload() {}

    func voices() -> [Voice] {
        [Voice(id: testVoice, name: "Test", language: "en", gender: .female)]
    }

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        lock.lock()
        calls += 1
        let shouldFail = failuresRemaining > 0
        if shouldFail { failuresRemaining -= 1 }
        lock.unlock()

        if shouldFail {
            throw TTSEngineError.modelMissing("synthetic failure")
        }
        return Array(repeating: 0.1, count: max(1, text.count * 1_200))
    }
}

/// Records the exact text handed to the engine, so normalisation before the
/// cache key is observable.
private final class RecordingEngine: TTSEngine {
    static let engineID = "recording"
    let requiresModelID = "recording"

    private let lock = NSLock()
    private var texts: [String] = []

    var recorded: [String] {
        lock.lock()
        defer { lock.unlock() }
        return texts
    }

    func load(progress: (Double) -> Void) async throws {}
    func unload() {}

    func voices() -> [Voice] {
        [Voice(id: testVoice, name: "Recording", language: "uk", gender: .female)]
    }

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        lock.lock()
        texts.append(text)
        lock.unlock()
        return Array(repeating: 0.1, count: max(1, text.count * 1_200))
    }
}

/// Holds every synthesis until the test releases it, so prefetch depth and
/// stale generations are observable without timing guesses.
private actor GatedEngine: TTSEngine {
    static let engineID = "gated"
    nonisolated let requiresModelID = "gated"

    private var waiters: [String: CheckedContinuation<Void, Never>] = [:]
    private var started: [String] = []
    private var active: Set<String> = []

    nonisolated func load(progress: (Double) -> Void) async throws {}
    nonisolated func unload() {}

    nonisolated func voices() -> [Voice] {
        [Voice(id: testVoice, name: "Gated", language: "en", gender: .female)]
    }

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        started.append(text)
        active.insert(text)
        await withCheckedContinuation { waiters[text] = $0 }
        active.remove(text)
        waiters[text] = nil
        return Array(repeating: 0.2, count: 120)
    }

    func release(_ text: String) {
        waiters.removeValue(forKey: text)?.resume()
    }

    func hasStarted(_ text: String) -> Bool {
        started.contains(text)
    }

    func activeCount() -> Int {
        active.count
    }

    func startedTexts() -> [String] {
        started
    }
}

private final class FailureRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var ids: [SentenceID] = []

    func record(_ id: SentenceID) {
        lock.lock()
        ids.append(id)
        lock.unlock()
    }

    var recorded: [SentenceID] {
        lock.lock()
        defer { lock.unlock() }
        return ids
    }
}

@Suite("Synthesis queue")
struct SynthesisQueueTests {
    @Test func sixtySentencesNeverStarvePlayback() async throws {
        let engine = GatedEngine()
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache())
        let window = makeSentences(60)
        await queue.load(window, voice: testVoice, rate: 1)

        for sentence in window {
            await waitUntil { await engine.hasStarted(sentence.text) }
            #expect(await engine.activeCount() <= 3)

            await engine.release(sentence.text)
            let audio = try await queue.next()
            #expect(audio?.sentence == sentence.id)
        }

        let tail = try await queue.next()
        #expect(tail == nil)
    }

    @Test func fakeEnginePlaysSixtySentencesInOrder() async throws {
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache())
        let window = makeSentences(60)
        await queue.load(window, voice: FakeTTSEngine.defaultVoiceID, rate: 1)

        for sentence in window {
            let audio = try await queue.next()
            #expect(audio?.sentence == sentence.id)
            #expect(audio?.samples.isEmpty == false)
        }
        let tail = try await queue.next()
        #expect(tail == nil)
    }

    @Test func resultsArriveInCursorOrderDespiteCompletionOrder() async throws {
        let engine = GatedEngine()
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache())
        let window = makeSentences(3)
        await queue.load(window, voice: testVoice, rate: 1)

        await waitUntil { await engine.startedTexts().count == 3 }
        // Finish the last sentences first.
        await engine.release(window[2].text)
        await engine.release(window[1].text)
        await engine.release(window[0].text)

        for sentence in window {
            let audio = try await queue.next()
            #expect(audio?.sentence == sentence.id)
        }
    }

    @Test func seekMidSynthesisDropsOlderGeneration() async throws {
        let engine = GatedEngine()
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache())
        let window = makeSentences(61)
        await queue.load(window, voice: testVoice, rate: 1)

        // Consume 0 and 1 so 2...4 are already in flight.
        for sentence in window[0...1] {
            await waitUntil { await engine.hasStarted(sentence.text) }
            await engine.release(sentence.text)
            _ = try await queue.next()
        }

        let oldGeneration = await queue.generation
        let pending = Task { try await queue.next(expectedGeneration: oldGeneration) }

        await queue.load(Array(window[40...]), voice: testVoice, rate: 1)
        for sentence in window[2...4] {
            await engine.release(sentence.text)
        }

        let stale = try? await pending.value
        #expect(stale == nil)

        await waitUntil { await engine.hasStarted(window[40].text) }
        await engine.release(window[40].text)
        let audio = try await queue.next()
        #expect(audio?.sentence == window[40].id)
    }

    @Test func longSentenceIsOneCursorStepWithContinuousAudio() async throws {
        let engine = CountingEngine()
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache())
        let text = String(repeating: "lorem ipsum dolor sit amet, ", count: 22)
        #expect(text.count > 600)

        let sentence = Sentence(
            id: SentenceID(bookID: UUID(), chapter: 0, index: 0),
            text: text
        )
        await queue.load([sentence], voice: testVoice, rate: 1)

        let audio = try await queue.next()
        let next = try await queue.next()
        #expect(audio?.sentence == sentence.id)
        #expect(next == nil)

        let samples = try #require(audio?.samples)
        let expected = SentenceChunker.chunks(of: text).reduce(0) { $0 + $1.count * 1_200 }
        #expect(samples.count == expected)
        #expect(audio!.duration > 20)
    }

    @Test func longSentenceChunksAtClauseBoundaries() {
        let text = String(repeating: "lorem ipsum dolor sit amet, ", count: 22)
        let chunks = SentenceChunker.chunks(of: text)

        #expect(chunks.count > 1)
        #expect(chunks.allSatisfy { $0.count <= SentenceChunker.limit })
        #expect(chunks.allSatisfy { !$0.isEmpty })

        let dense = { (value: String) in value.filter { !$0.isWhitespace } }
        #expect(dense(chunks.joined()) == dense(text))
    }

    @Test func secondPlayOfTheSameSentenceUsesTheCache() async throws {
        let engine = CountingEngine()
        let cache = temporaryCache()
        let queue = SynthesisQueue(engine: engine, cache: cache)
        let window = makeSentences(1)

        await queue.load(window, voice: testVoice, rate: 1)
        let first = try await queue.next()
        #expect(first != nil)
        #expect(engine.callCount == 1)

        let key = AudioCache.key(
            text: window[0].text,
            voiceID: testVoice,
            engineID: CountingEngine.engineID,
            rate: 1
        )
        let url = await cache.fileURL(bookID: window[0].id.bookID, key: key)
        #expect(url.lastPathComponent == "\(key).wav")
        #expect(FileManager.default.fileExists(atPath: url.path))

        await queue.load(window, voice: testVoice, rate: 1)
        let second = try await queue.next()
        #expect(second?.samples.count == first?.samples.count)
        #expect(engine.callCount == 1)
    }

    @Test func joinsWrappedWordBeforeTheCacheKey() async throws {
        let engine = RecordingEngine()
        let cache = temporaryCache()
        let sentence = Sentence(
            id: SentenceID(bookID: UUID(), chapter: 0, index: 0),
            text: "Це сво- їм словом."
        )

        let queue = SynthesisQueue(engine: engine, cache: cache)
        await queue.load([sentence], voice: testVoice, rate: 1)
        _ = try await queue.next()
        #expect(engine.recorded == ["Це своїм словом."])

        let key = AudioCache.key(
            text: "Це своїм словом.",
            voiceID: testVoice,
            engineID: RecordingEngine.engineID,
            rate: 1
        )
        let url = await cache.fileURL(bookID: sentence.id.bookID, key: key)
        #expect(FileManager.default.fileExists(atPath: url.path))

        let replay = SynthesisQueue(engine: engine, cache: cache)
        await replay.load([sentence], voice: testVoice, rate: 1)
        _ = try await replay.next()
        #expect(engine.recorded.count == 1)
    }

    @Test func cacheStaysUnderCapAndEvictsOldest() async throws {
        // 100 samples = 44 + 200 = 244-byte WAV.
        let cache = temporaryCache(limitBytes: 488)
        let bookID = UUID()
        let a = AudioCache.key(text: "a", voiceID: testVoice, engineID: "counting", rate: 1)
        let b = AudioCache.key(text: "b", voiceID: testVoice, engineID: "counting", rate: 1)
        let c = AudioCache.key(text: "c", voiceID: testVoice, engineID: "counting", rate: 1)
        let samples = Array(repeating: Float(0.1), count: 100)

        await cache.store(samples, bookID: bookID, key: a)
        await cache.store(samples, bookID: bookID, key: b)
        #expect(await cache.audio(bookID: bookID, key: a) != nil) // a is now recently used
        await cache.store(samples, bookID: bookID, key: c)

        #expect(await cache.audio(bookID: bookID, key: a) != nil)
        #expect(await cache.audio(bookID: bookID, key: b) == nil)
        #expect(await cache.audio(bookID: bookID, key: c) != nil)
        #expect(await cache.totalBytes <= 488)
    }

    @Test func failureRetriesOnceThenReportsToStop() async throws {
        let engine = CountingEngine(failuresBeforeSuccess: 10)
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache(), policy: .stop)
        await queue.load(makeSentences(1), voice: testVoice, rate: 1)

        await #expect(throws: SynthesisQueue.QueueError.self) {
            _ = try await queue.next()
        }
        #expect(engine.callCount == 2)
    }

    @Test func firstFailureRetriesSuccessfully() async throws {
        let engine = CountingEngine(failuresBeforeSuccess: 1)
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache())
        await queue.load(makeSentences(1), voice: testVoice, rate: 1)

        let audio = try await queue.next()
        #expect(audio != nil)
        #expect(engine.callCount == 2)
    }

    @Test func skipPolicyReportsAndContinues() async throws {
        let engine = CountingEngine(failuresBeforeSuccess: 2)
        let recorder = FailureRecorder()
        let queue = SynthesisQueue(engine: engine, cache: temporaryCache(), policy: .skip)
        let window = makeSentences(2)
        await queue.setFailureHandler { id, _ in recorder.record(id) }
        await queue.load(window, voice: testVoice, rate: 1)

        let audio = try await queue.next()
        #expect(audio?.sentence == window[1].id)
        #expect(recorder.recorded == [window[0].id])
        #expect(engine.callCount == 3)
    }
}
