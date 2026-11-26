import Foundation

/// One step of narration. `narration` feeds the source sentence to the queue;
/// `translatedNarration` first waits for its translation and appends that text
/// to the same queue. Translation runs ahead, synthesis follows, and the
/// coordinator's cursor only sees one sentence identity either way.
actor NarrationPipeline {
    enum Mode: Equatable {
        case narration
        case translatedNarration
    }

    enum PipelineError: Error {
        case translationUnavailable
        case missingContext(SentenceID)
    }

    private let queue: SynthesisQueue
    private var prefetcher: TranslationPrefetcher?

    private var source: [Sentence] = []
    private var startIndex = 0
    private var served = 0
    private var prepared = 0
    private var mode: Mode = .narration
    private var voice = ""
    private var rate: Float = 1
    private var language = "und"
    private var contexts: [Int: TranslationContext] = [:]
    private var translatedChapter: Int?

    private var generation = 0
    private var preparing: Task<Void, Never>?
    private var prepareError: Error?
    private var waiters: [Int: [UUID: CheckedContinuation<Void, Error>]] = [:]

    init(queue: SynthesisQueue, prefetcher: TranslationPrefetcher? = nil) {
        self.queue = queue
        self.prefetcher = prefetcher
    }

    var currentMode: Mode { mode }

    /// Start, seek or mode change. A new generation makes every translation
    /// still in flight for the old cursor stale.
    func load(
        _ sentences: [Sentence],
        at index: Int,
        voice: String,
        rate: Float,
        language: String = "und",
        mode: Mode,
        prefetcher: TranslationPrefetcher?,
        contexts: [Int: TranslationContext]
    ) async {
        generation += 1
        let gen = generation
        preparing?.cancel()
        preparing = nil
        prepareError = nil
        resumeWaiters(throwing: CancellationError())
        await prefetcher?.cancel()
        await self.prefetcher?.cancel()

        source = sentences
        startIndex = index
        served = 0
        prepared = index
        self.mode = mode
        self.voice = voice
        self.rate = rate
        self.language = language
        self.prefetcher = prefetcher
        self.contexts = contexts
        translatedChapter = nil

        switch mode {
        case .narration:
            await queue.load(Array(sentences[index...]), voice: voice, rate: rate, language: language)
        case .translatedNarration:
            // The queue learns each translated sentence as it becomes ready.
            await queue.load([], voice: voice, rate: rate, language: language)
            startPreparing(generation: gen)
        }
    }

    /// The next audio buffer, or nil only when the source is truly exhausted.
    /// In translated mode this suspends on the translation instead of handing
    /// playback an untranslated sentence.
    func step() async throws -> SynthesisQueue.Audio? {
        guard !source.isEmpty else { return nil }

        switch mode {
        case .narration:
            return try await queue.next()
        case .translatedNarration:
            while true {
                let index = startIndex + served
                guard index < source.count else { return nil }
                try await awaitPrepared(index)
                if let audio = try await queue.next() {
                    served += 1
                    return audio
                }
                if prepared <= index { continue }
                return nil
            }
        }
    }

    /// Pause/stop: cancel synthesis and translation without losing the window.
    /// The caller bumps its own generation, so no late result can reach it.
    func pause() async {
        generation += 1
        preparing?.cancel()
        preparing = nil
        resumeWaiters(throwing: CancellationError())
        await prefetcher?.cancel()
        await queue.cancel()
    }

    /// Resume after a pause. Translations already delivered stay in the queue;
    /// the worker restarts from the first sentence it had not appended.
    func resume() {
        generation += 1
        guard mode == .translatedNarration, preparing == nil, prepared < source.count else { return }
        startPreparing(generation: generation)
    }

    // MARK: - Translation ahead

    private func startPreparing(generation gen: Int) {
        preparing = Task { [weak self] in
            await self?.prepare(generation: gen)
        }
    }

    private func prepare(generation gen: Int) async {
        defer {
            if gen == generation { preparing = nil }
        }

        while gen == generation, prepared < source.count {
            let sentence = source[prepared]
            do {
                let text = try await translatedText(for: sentence)
                guard gen == generation else { return }
                await queue.append([Sentence(id: sentence.id, text: text)], language: language)
                guard gen == generation else { return }
                prepared += 1
                resumePreparedWaiters()
            } catch is CancellationError {
                return
            } catch {
                guard gen == generation else { return }
                prepareError = error
                resumeWaiters(throwing: error)
                return
            }
        }
    }

    private func translatedText(for sentence: Sentence) async throws -> String {
        guard let prefetcher else { throw PipelineError.translationUnavailable }
        if translatedChapter != sentence.id.chapter {
            guard let context = contexts[sentence.id.chapter] else {
                throw PipelineError.missingContext(sentence.id)
            }
            let chapter = source.filter { $0.id.chapter == sentence.id.chapter }
            await prefetcher.start(chapter, at: sentence.id, context: context)
            translatedChapter = sentence.id.chapter
        }
        do {
            return try await prefetcher.awaitNext(sentence.id)
        } catch is CancellationError {
            // Cancellation is a pause or a seek, never a reason to speak.
            throw CancellationError()
        } catch {
            // A model that answers with nothing (T046 measured one empty answer
            // in twenty for Qwen3-1.7B en → uk) must not end the session: speak
            // the source sentence and keep the audio flowing.
            return sentence.text
        }
    }

    private func awaitPrepared(_ index: Int) async throws {
        if prepared > index { return }
        if let prepareError { throw prepareError }

        let token = UUID()
        try Task.checkCancellation()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if prepared > index {
                    continuation.resume()
                    return
                }
                if let prepareError {
                    continuation.resume(throwing: prepareError)
                    return
                }
                waiters[index, default: [:]][token] = continuation
            }
        } onCancel: {
            Task { await self.cancelWaiter(index, token: token) }
        }
    }

    private func cancelWaiter(_ index: Int, token: UUID) {
        guard let continuation = waiters[index]?.removeValue(forKey: token) else { return }
        if waiters[index]?.isEmpty == true { waiters[index] = nil }
        continuation.resume(throwing: CancellationError())
    }

    private func resumePreparedWaiters() {
        let ready = waiters.filter { $0.key < prepared }
        for (index, continuations) in ready {
            waiters[index] = nil
            for continuation in continuations.values {
                continuation.resume()
            }
        }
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
}
