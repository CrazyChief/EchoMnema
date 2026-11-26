import Foundation

/// Keeps the translated window ahead of the reading cursor. A single worker
/// drains nearest-first, so a slow engine delays the next spoken sentence
/// least. A seek or chapter change bumps the generation; results still in
/// flight for the old cursor are discarded instead of shown.
actor TranslationPrefetcher {
    /// The reader's display window: the sentence on the reading line plus two.
    /// Playback keeps the wider `lookahead` so narration never waits.
    nonisolated static let displayWindowAhead = 2

    enum PrefetchError: Error, Equatable {
        case sentenceNotInChapter(SentenceID)
        case engineReturnedWrongCount(expected: Int, actual: Int)
    }

    private let engine: TranslationEngine
    private let cache: TranslationCache?
    private let lookahead: Int
    private let lowWater: Int
    private let batchSize: Int

    private(set) var generation = 0
    /// Set by `start` when stale-prompt translations were dropped; the reader
    /// shows a "re-translating" warning.
    private(set) var promptChanged = false
    private var promptHash = ""

    private var sentences: [Sentence] = []
    private var indexByID: [SentenceID: Int] = [:]
    private var context = TranslationContext(targetLanguage: "")
    private var cursorIndex = 0
    private var translations: [SentenceID: String] = [:]
    private var inFlight: Set<SentenceID> = []
    private var waiters: [SentenceID: [UUID: CheckedContinuation<String, Error>]] = [:]
    private var worker: Task<Void, Never>?

    /// `lookahead` counts sentences after the cursor, so the window is
    /// `cursor...cursor+lookahead`.
    init(
        engine: TranslationEngine,
        cache: TranslationCache? = nil,
        lookahead: Int = 12,
        lowWater: Int = 2
    ) {
        self.engine = engine
        self.cache = cache
        self.lookahead = max(1, lookahead)
        self.lowWater = max(1, lowWater)
        // Prompt engines need one prompt per sentence; array engines batch.
        self.batchSize = type(of: engine).supportsPrompt ? 1 : 8
    }

    var lowWaterMark: Int { lowWater }

    /// New chapter: drop every translation and start from `cursor`. A prompt
    /// change also drops the book's translations built under the old prompt.
    func start(_ sentences: [Sentence], at cursor: SentenceID, context: TranslationContext) async {
        generation += 1
        stopWorker()
        resumeWaiters(throwing: CancellationError())
        self.sentences = sentences
        indexByID = Dictionary(
            uniqueKeysWithValues: sentences.enumerated().map { ($1.id, $0) }
        )
        self.context = context
        translations.removeAll()
        cursorIndex = indexByID[cursor] ?? 0
        promptHash = type(of: engine).supportsPrompt
            ? TranslationPrompt.promptHash(engineID: type(of: engine).engineID, context: context)
            : ""
        promptChanged = false
        if let cache, type(of: engine).supportsPrompt, let bookID = sentences.first?.id.bookID {
            promptChanged = await cache.invalidate(promptHash: promptHash, bookID: bookID) > 0
        }
        startWorker()
    }

    /// Same chapter seek. Completed translations are kept; queued work is not.
    func seek(to cursor: SentenceID) {
        guard let index = indexByID[cursor] else { return }
        restart(at: index)
    }

    /// Called on every sentence boundary. A jump outside the current window is
    /// treated as a seek, so landing at the end never drains the chapter.
    func ensureWindow(_ cursor: SentenceID) {
        guard let index = indexByID[cursor] else { return }
        focus(on: index)
    }

    /// Suspends until the sentence exists. The caller never receives an
    /// untranslated sentence: playback is meant to pause above this call.
    func awaitNext(_ cursor: SentenceID) async throws -> String {
        guard let index = indexByID[cursor] else {
            throw PrefetchError.sentenceNotInChapter(cursor)
        }
        focus(on: index)
        return try await wait(for: cursor)
    }

    /// The rest of the reader's display window. Moving the cursor here would
    /// slide a `current + 2` window onto the next sentence on every await, so
    /// translating the window must not re-arm it.
    func awaitWindow(_ cursor: SentenceID) async throws -> String {
        guard indexByID[cursor] != nil else {
            throw PrefetchError.sentenceNotInChapter(cursor)
        }
        startWorker()
        return try await wait(for: cursor)
    }

    private func wait(for cursor: SentenceID) async throws -> String {
        if let text = translations[cursor] { return text }

        let token = UUID()
        try Task.checkCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiters[cursor, default: [:]][token] = continuation
            }
        } onCancel: {
            Task { await self.cancelWaiter(cursor, token: token) }
        }
    }

    /// Pause/stop: nothing from the old generation may reach the reader.
    func cancel() {
        print("T058 window cancelled generation=\(generation) pending=\(inFlight.count)")
        generation += 1
        stopWorker()
        resumeWaiters(throwing: CancellationError())
    }

    func translation(for cursor: SentenceID) -> String? {
        translations[cursor]
    }

    /// Consecutive translated sentences after `cursor`, capped by the window.
    func readyAhead(_ cursor: SentenceID) -> Int {
        guard let index = indexByID[cursor] else { return 0 }
        var count = 0
        var next = index + 1
        while next < sentences.count,
              next <= index + lookahead,
              translations[sentences[next].id] != nil {
            count += 1
            next += 1
        }
        return count
    }

    /// The player pauses before a sentence when this is true.
    func needsMorePreparation(_ cursor: SentenceID) -> Bool {
        readyAhead(cursor) < lowWater
    }

    // MARK: - Cursor

    private func focus(on index: Int) {
        if index < cursorIndex || index > cursorIndex + lookahead {
            restart(at: index)
        } else {
            cursorIndex = index
            startWorker()
        }
    }

    private func restart(at index: Int) {
        generation += 1
        stopWorker()
        resumeWaiters(throwing: CancellationError())
        cursorIndex = index
        startWorker()
    }

    private func stopWorker() {
        worker?.cancel()
        worker = nil
        inFlight.removeAll()
    }

    private func cancelWaiter(_ cursor: SentenceID, token: UUID) {
        guard let continuation = waiters[cursor]?.removeValue(forKey: token) else { return }
        if waiters[cursor]?.isEmpty == true { waiters[cursor] = nil }
        continuation.resume(throwing: CancellationError())
    }

    private func resumeWaiters(throwing error: Error) {
        let pending = waiters
        waiters.removeAll()
        for continuations in pending.values {
            for continuation in continuations.values {
                continuation.resume(throwing: error)
            }
        }
    }

    // MARK: - Worker

    private func startWorker() {
        guard worker == nil else { return }
        let gen = generation
        worker = Task { [weak self] in
            await self?.drain(generation: gen)
        }
    }

    private func drain(generation gen: Int) async {
        defer {
            if gen == generation { worker = nil }
        }

        while gen == generation {
            let batch = nextBatch()
            guard !batch.isEmpty else { return }

            var misses: [Sentence] = []
            if let cache {
                for sentence in batch {
                    if let cached = await cache.get(
                        cacheKey(for: sentence),
                        bookID: sentence.id.bookID
                    ) {
                        store(cached, for: sentence.id)
                    } else {
                        misses.append(sentence)
                    }
                }
            } else {
                misses = batch
            }
            guard !misses.isEmpty else { continue }
            for sentence in misses { inFlight.insert(sentence.id) }

            do {
                print(
                    "T058 window engine_call sentences=\(misses.count) "
                        + "first=\(misses[0].id.chapter):\(misses[0].id.index)"
                )
                let texts = try await engine.translate(
                    misses,
                    context: context(for: misses[0].id)
                )
                guard gen == generation else { return }
                guard texts.count == misses.count else {
                    throw PrefetchError.engineReturnedWrongCount(
                        expected: misses.count,
                        actual: texts.count
                    )
                }
                for (sentence, text) in zip(misses, texts) {
                    if let cache {
                        await cache.put(
                            cacheKey(for: sentence),
                            text: text,
                            bookID: sentence.id.bookID,
                            chapter: sentence.id.chapter,
                            promptHash: promptHash
                        )
                    }
                    store(text, for: sentence.id)
                }
            } catch is CancellationError {
                for sentence in misses { inFlight.remove(sentence.id) }
                return
            } catch {
                guard gen == generation else { return }
                for sentence in misses {
                    resolveWaiters(sentence.id, throwing: error)
                }
                for sentence in misses { inFlight.remove(sentence.id) }
                return
            }

            for sentence in misses { inFlight.remove(sentence.id) }
        }
    }

    /// Nearest-first: scan from the cursor and take the first missing sentence.
    private func nextBatch() -> [Sentence] {
        let start = min(cursorIndex, sentences.count)
        let end = min(start + lookahead + 1, sentences.count)
        guard start < end else { return [] }

        var batch: [Sentence] = []
        batch.reserveCapacity(batchSize)
        for index in start..<end {
            let sentence = sentences[index]
            if translations[sentence.id] != nil || inFlight.contains(sentence.id) { continue }
            batch.append(sentence)
            if batch.count == batchSize { break }
        }
        return batch
    }

    private func context(for cursor: SentenceID) -> TranslationContext {
        guard type(of: engine).supportsPrompt,
              let index = indexByID[cursor] else { return context }
        var perSentence = context
        let limit = type(of: engine).maxContextSentences
        let begin = max(0, index - limit)
        perSentence.previousSentences = sentences[begin..<index].map(\.text)
        return perSentence
    }

    private func cacheKey(for sentence: Sentence) -> String {
        TranslationCache.key(
            text: sentence.text,
            engineID: type(of: engine).engineID,
            targetLanguage: context.targetLanguage,
            promptHash: promptHash
        )
    }

    private func store(_ text: String, for cursor: SentenceID) {
        translations[cursor] = text
        guard let continuations = waiters.removeValue(forKey: cursor) else { return }
        for continuation in continuations.values {
            continuation.resume(returning: text)
        }
    }

    private func resolveWaiters(_ cursor: SentenceID, throwing error: Error) {
        guard let continuations = waiters.removeValue(forKey: cursor) else { return }
        for continuation in continuations.values {
            continuation.resume(throwing: error)
        }
    }
}
