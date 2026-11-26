import Foundation

/// Keeps up to `depth` sentences synthesised ahead of the voice and returns
/// them in cursor order. A seek or voice change bumps the generation, so a
/// result produced for the old cursor is discarded instead of played.
actor SynthesisQueue {
    struct Audio {
        let sentence: SentenceID
        let samples: [Float]

        var duration: TimeInterval {
            Double(samples.count) / TTSAudioFormat.sampleRate
        }
    }

    enum FailurePolicy {
        /// Stop and let the coordinator show its toast (the default).
        case stop
        /// Report the failure and continue with the next sentence.
        case skip
    }

    enum QueueError: Error {
        case staleGeneration
        case synthesisFailed(SentenceID, Error)
    }

    private enum TaskResult {
        case success([Float])
        case failure(Error)
    }

    private let engine: TTSEngine
    private let cache: AudioCache
    private let depth: Int

    private(set) var generation = 0
    var policy: FailurePolicy
    var onFailure: ((SentenceID, Error) -> Void)?

    private var window: [Sentence] = []
    private var position = 0
    private var voice = ""
    private var rate: Float = 1
    private var language = "und"
    private var tasks: [SentenceID: Task<TaskResult, Never>] = [:]

    init(
        engine: TTSEngine,
        cache: AudioCache,
        depth: Int = 3,
        policy: FailurePolicy = .stop
    ) {
        self.engine = engine
        self.cache = cache
        self.depth = max(1, depth)
        self.policy = policy
    }

    /// Start, seek or voice/rate change. One generation bump invalidates every
    /// result still in flight; `Task.cancel()` alone cannot stop a blocked
    /// ONNX call.
    func load(_ sentences: [Sentence], voice: String, rate: Float, language: String = "und") {
        generation += 1
        cancelInFlight()
        window = sentences
        position = 0
        self.voice = voice
        self.rate = rate
        self.language = language
        startPrefetch()
    }

    /// Extends the window without bumping the generation: the translation
    /// pipeline appends each sentence once its translated text exists.
    func append(_ sentences: [Sentence], language: String? = nil) {
        if let language { self.language = language }
        let known = Set(window.map(\.id))
        let fresh = sentences.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return }
        window.append(contentsOf: fresh)
        startPrefetch()
    }

    func setFailureHandler(_ handler: ((SentenceID, Error) -> Void)?) {
        onFailure = handler
    }

    /// Pause/stop: keep the window, but nothing from the old generation may
    /// reach the audio graph when it finishes.
    func cancel() {
        generation += 1
        cancelInFlight()
    }

    /// The next sentence in cursor order. Prefetch has normally finished it
    /// already; completion order of the underlying tasks does not matter.
    func next(expectedGeneration: Int? = nil) async throws -> Audio? {
        if let expectedGeneration, expectedGeneration != generation {
            throw QueueError.staleGeneration
        }

        while position < window.count {
            let capturedGeneration = generation
            let sentence = window[position]
            position += 1

            let task = tasks[sentence.id] ?? makeTask(for: sentence)
            tasks[sentence.id] = task
            let result = await task.value
            tasks[sentence.id] = nil
            startPrefetch()

            guard capturedGeneration == generation else {
                throw QueueError.staleGeneration
            }

            switch result {
            case .success(let samples):
                return Audio(sentence: sentence.id, samples: samples)
            case .failure(let error):
                onFailure?(sentence.id, error)
                if policy == .stop {
                    throw QueueError.synthesisFailed(sentence.id, error)
                }
            }
        }
        return nil
    }

    private func startPrefetch() {
        let end = min(position + depth, window.count)
        guard position < end else { return }
        for sentence in window[position..<end] where tasks[sentence.id] == nil {
            tasks[sentence.id] = makeTask(for: sentence)
        }
    }

    private func cancelInFlight() {
        for task in tasks.values {
            task.cancel()
        }
        tasks.removeAll()
    }

    private func makeTask(for sentence: Sentence) -> Task<TaskResult, Never> {
        let engine = engine
        let voice = voice
        let rate = rate
        let cache = cache
        let bookID = sentence.id.bookID
        let language = language
        let text = NumberSpeller.spell(
            NarrationTextNormalizer.joinHyphenated(sentence.text),
            language: language
        )
        let key = AudioCache.key(
            text: text,
            voiceID: voice,
            engineID: type(of: engine).engineID,
            rate: rate
        )

        return Task.detached(priority: .userInitiated) {
            if let cached = await cache.audio(bookID: bookID, key: key) {
                return .success(cached)
            }
            do {
                let samples = try await Self.synthesise(text, engine: engine, voice: voice, rate: rate)
                await cache.store(samples, bookID: bookID, key: key)
                return .success(samples)
            } catch {
                return .failure(error)
            }
        }
    }

    /// Splits long sentences at clause boundaries, synthesises the chunks and
    /// joins them; the caller still sees one sentence and one cursor step.
    private static func synthesise(
        _ text: String,
        engine: TTSEngine,
        voice: String,
        rate: Float
    ) async throws -> [Float] {
        var samples: [Float] = []
        for chunk in SentenceChunker.chunks(of: text) {
            samples.append(contentsOf: try await synthesiseWithRetry(chunk, engine: engine, voice: voice, rate: rate))
        }
        return samples
    }

    private static func synthesiseWithRetry(
        _ text: String,
        engine: TTSEngine,
        voice: String,
        rate: Float
    ) async throws -> [Float] {
        var lastError: Error?
        for attempt in 0..<2 {
            do {
                return try await engine.synthesize(text, voice: voice, rate: rate)
            } catch {
                lastError = error
                if attempt == 0 {
                    try Task.checkCancellation()
                }
            }
        }
        throw lastError ?? TTSEngineError.notLoaded
    }
}

/// TTS-safe sub-chunks for a sentence longer than `limit`. Clause punctuation
/// (` , ; :`) near the midpoint wins; a word boundary is the fallback.
enum SentenceChunker {
    static let limit = 400

    static func chunks(of text: String, limit: Int = SentenceChunker.limit) -> [String] {
        guard limit > 0, text.count > limit else { return [text] }

        var chunks: [String] = []
        var start = text.startIndex
        while text.distance(from: start, to: text.endIndex) > limit {
            let remaining = text[start...]
            let target = min(remaining.count / 2, limit)
            let offset = splitOffset(in: remaining, target: target, limit: limit)
            let split = remaining.index(remaining.startIndex, offsetBy: offset)

            let chunk = remaining[..<split].trimmingCharacters(in: .whitespacesAndNewlines)
            if !chunk.isEmpty {
                chunks.append(chunk)
            }
            start = split
            while start < text.endIndex, text[start].isWhitespace {
                start = text.index(after: start)
            }
        }

        let tail = text[start...].trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty {
            chunks.append(tail)
        }
        return chunks
    }

    private static func splitOffset(in text: Substring, target: Int, limit: Int) -> Int {
        let count = text.count
        guard count > 1 else { return count }
        let upper = min(limit, count - 1)
        let lower = max(1, min(target - 80, upper))

        var clause: Int?
        var word: Int?
        var offset = 0
        var index = text.startIndex
        while index < text.endIndex, offset <= upper {
            let next = text.index(after: index)
            let character = text[index]

            if ",;:".contains(character),
               next < text.endIndex,
               text[next].isWhitespace,
               offset + 1 >= lower,
               offset + 1 <= upper,
               nearest(offset + 1, to: target, than: clause) {
                clause = offset + 1
            }
            if character.isWhitespace,
               offset > 0,
               offset >= lower,
               offset <= upper,
               nearest(offset, to: target, than: word) {
                word = offset
            }

            offset += 1
            index = next
        }
        return clause ?? word ?? min(target, upper)
    }

    private static func nearest(_ candidate: Int, to target: Int, than current: Int?) -> Bool {
        guard let current else { return true }
        return abs(candidate - target) < abs(current - target)
    }
}
