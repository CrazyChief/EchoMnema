import Combine
import Foundation

/// Global narration defaults. A book overrides them through `BookSettings`.
enum NarrationDefaults {
    static let voiceKey = "narration.default.voiceID"
    static let rateKey = "narration.default.rate"
    static let rate: Float = 1
    static let rateRange: ClosedRange<Float> = 0.5...2
    static let rateOptions: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]
    static let prefetchKey = "narration.default.prefetchDepth"
    static let prefetchDepth = 2
    static let prefetchRange = 1...4

    /// Clamped so a stale or hand-edited default never asks for an unsafe window.
    static var resolvedPrefetchDepth: Int {
        let stored = UserDefaults.standard.object(forKey: prefetchKey) as? Int ?? prefetchDepth
        return min(max(stored, prefetchRange.lowerBound), prefetchRange.upperBound)
    }
}

/// The only writer of the reading cursor while narrating. It owns the sentence
/// window, keeps two buffers ahead in `AudioGraph`, and turns transport taps
/// into a queue generation bump so stale synthesis never reaches the speaker.
@MainActor
final class PlaybackCoordinator: ObservableObject {
    enum State: Equatable {
        case idle
        case playing
        case paused
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var cursor: SentenceID?
    @Published private(set) var chapterIndex = 0
    /// True while translated narration has run out of prepared sentences and
    /// playback is paused instead of switching to the source language.
    @Published private(set) var isTranslating = false

    var onError: ((SentenceID, Error) -> Void)?
    var onFinished: (() -> Void)?

    private let sentences: [Sentence]
    private let chapterOrder: [Int]
    private let firstIndex: [Int: Int]
    private let queue: SynthesisQueue
    private let pipeline: NarrationPipeline
    private let graph: AudioGraph
    private let language: String
    private(set) var voice: String
    private(set) var rate: Float
    private(set) var narrationMode: NarrationPipeline.Mode
    private var prefetcher: TranslationPrefetcher?
    private var translationContexts: [Int: TranslationContext]
    private let depth: Int

    private var index = 0
    private var generation = 0
    private var fetchToken: Int?
    /// Synthesised at the new rate while the current buffer finishes.
    private var pendingReplacement: SynthesisQueue.Audio?
    private var sourceExhausted = false
    private var requestedPlaying = false
    private var finished = false
    /// A translated session waiting for the next sentence may resume with one
    /// buffer; only the first start needs two buffers.
    private var stalled = false
    /// Offset where the first still-playing buffer starts; cleared at a boundary.
    private var bufferOffset: TimeInterval = 0
    /// Offset to cut from the next buffer once, after a seek.
    private var pendingTrim: TimeInterval = 0

    init(
        document: BookDocument,
        start: SentenceID? = nil,
        queue: SynthesisQueue,
        graph: AudioGraph? = nil,
        voice: String,
        rate: Float = 1,
        language: String = "und",
        prefetcher: TranslationPrefetcher? = nil,
        narrationMode: NarrationPipeline.Mode = .narration,
        translationContexts: [Int: TranslationContext] = [:],
        depth: Int = 2
    ) {
        var flat: [Sentence] = []
        var chapters: [Int] = []
        var starts: [Int: Int] = [:]

        for chapter in document.chapters.sorted(by: { $0.index < $1.index }) {
            let chapterSentences = chapter.paragraphs.flatMap(\.sentences)
            guard !chapterSentences.isEmpty else { continue }
            chapters.append(chapter.index)
            starts[chapter.index] = flat.count
            flat.append(contentsOf: chapterSentences)
        }

        sentences = flat
        chapterOrder = chapters
        firstIndex = starts
        self.queue = queue
        self.pipeline = NarrationPipeline(queue: queue, prefetcher: prefetcher)
        self.graph = graph ?? AudioGraph()
        self.voice = voice
        self.rate = rate
        self.language = language
        self.prefetcher = prefetcher
        self.narrationMode = narrationMode
        self.translationContexts = translationContexts
        self.depth = max(1, depth)
        index = start.flatMap { wanted in flat.firstIndex { $0.id == wanted } } ?? 0
        cursor = flat.indices.contains(index) ? flat[index].id : nil
        chapterIndex = cursor?.chapter ?? 0

        self.graph.onBoundary = { [weak self] next in
            self?.boundary(next)
        }
        self.graph.onError = { [weak self] error in
            guard let self, let id = self.cursor else { return }
            self.fail(id, error)
        }
    }

    /// Playback position inside the current sentence. `PlaybackTimeline` and the
    /// reader use this for the in-sentence offset; it freezes on pause.
    var currentOffset: TimeInterval {
        guard graph.scheduledSentenceCount > 0, graph.state != .idle else {
            return bufferOffset
        }
        return bufferOffset + graph.elapsedInCurrentSentence
    }

    func play() {
        guard !sentences.isEmpty else { return }
        requestedPlaying = true

        if state == .paused, graph.scheduledSentenceCount > 0 {
            graph.play()
            state = graph.state == .playing ? .playing : .paused
            Task { @MainActor in
                await self.pipeline.resume()
                self.ensureAhead()
            }
            return
        }

        if graph.scheduledSentenceCount == 0 {
            load(at: index, offset: bufferOffset)
        } else {
            graph.play()
            state = graph.state == .playing ? .playing : .idle
            ensureAhead()
        }
    }

    func pause() {
        requestedPlaying = false
        generation += 1
        if state == .playing {
            graph.pause()
            state = .paused
        }
        isTranslating = false
        stalled = false
        Task { @MainActor in await self.pipeline.pause() }
    }

    func togglePlayPause() {
        state == .playing ? pause() : play()
    }

    /// Re-synthesises the queued successor now and swaps it in at the very next
    /// boundary. The buffer that is already speaking is never stopped mid-sentence.
    func setRate(_ newRate: Float) {
        let clamped = min(max(newRate, NarrationDefaults.rateRange.lowerBound), NarrationDefaults.rateRange.upperBound)
        guard clamped != rate else { return }
        rate = clamped
        guard !sentences.isEmpty, !finished else { return }
        pendingReplacement = nil
        if narrationMode == .translatedNarration {
            // The queued successor is translated text; re-synthesising it
            // directly would bypass the prefetcher, so restart this sentence.
            load(at: index, offset: 0)
            return
        }
        generation += 1
        let token = generation
        guard graph.scheduledSentenceCount > 0 else {
            fetchToken = nil
            if requestedPlaying {
                load(at: index, offset: 0)
            }
            return
        }
        guard index + 1 < sentences.count else {
            fetchToken = nil
            return
        }
        let current = index
        let window = Array(sentences[(current + 1)...])
        let voice = voice
        let queue = queue
        fetchToken = token
        sourceExhausted = false
        Task { @MainActor in
            await queue.load(window, voice: voice, rate: clamped)
            guard token == self.generation else { return }
            let audio: SynthesisQueue.Audio?
            do {
                audio = try await queue.next(expectedGeneration: token)
            } catch {
                audio = nil
            }
            guard token == self.generation else { return }
            self.finishFetch(token)
            if let audio,
               self.index == current,
               self.cursor == self.sentences[current].id {
                // The successor is ready before the boundary. Hold it here; the
                // boundary callback swaps it in without touching the current buffer.
                self.pendingReplacement = audio
            } else {
                self.ensureAhead()
            }
        }
    }
    /// Re-synthesises from the sentence that is being spoken now, not from the
    /// chapter start. Playback resumes at that sentence from time zero.
    func setVoice(_ newVoice: String) {
        guard newVoice != voice else { return }
        voice = newVoice
        guard !sentences.isEmpty, !finished else { return }
        load(at: index, offset: 0)
    }

    /// Translation toggled or its target changed. Reload the sentence being
    /// spoken so the switch never happens mid-sentence.
    func setNarrationMode(
        _ mode: NarrationPipeline.Mode,
        prefetcher: TranslationPrefetcher?,
        contexts: [Int: TranslationContext]
    ) {
        let samePrefetcher = prefetcher === self.prefetcher
        guard mode != narrationMode || !samePrefetcher || contexts != translationContexts else { return }
        narrationMode = mode
        self.prefetcher = prefetcher
        translationContexts = contexts
        guard !sentences.isEmpty, !finished else { return }
        load(at: index, offset: 0)
    }
    func nextSentence() {
        move(to: index + 1)
    }

    func previousSentence() {
        move(to: index - 1)
    }

    func nextChapter() {
        guard let current = cursor,
              let chapter = chapterOrder.first(where: { $0 > current.chapter }),
              let target = firstIndex[chapter]
        else { return }
        move(to: target)
    }

    func previousChapter() {
        guard let current = cursor else { return }
        if let chapter = chapterOrder.last(where: { $0 < current.chapter }),
           let target = firstIndex[chapter] {
            move(to: target)
        } else {
            move(to: 0)
        }
    }

    func seek(within offset: TimeInterval) {
        guard !sentences.isEmpty else { return }
        load(at: index, offset: max(0, offset))
    }

    /// Chapter-list taps and reader taps land here.
    func seek(to sentence: SentenceID) {
        guard let target = sentences.firstIndex(where: { $0.id == sentence }) else { return }
        finished = false
        load(at: target, offset: 0)
    }

    private func move(to target: Int) {
        guard !sentences.isEmpty else { return }
        let clamped = min(max(target, 0), sentences.count - 1)
        guard clamped != index || finished else { return }
        finished = false
        load(at: clamped, offset: 0)
    }

    private func load(at target: Int, offset: TimeInterval) {
        generation += 1
        let token = generation

        index = target
        bufferOffset = max(0, offset)
        pendingTrim = bufferOffset
        sourceExhausted = false
        fetchToken = nil
        pendingReplacement = nil
        isTranslating = false
        stalled = false
        cursor = sentences[target].id
        chapterIndex = cursor?.chapter ?? 0
        graph.reset()
        if requestedPlaying {
            state = .idle
        }

        let voice = voice
        let rate = rate
        let mode = narrationMode
        let prefetcher = prefetcher
        let contexts = translationContexts
        Task { @MainActor in
            await self.pipeline.load(
                self.sentences,
                at: target,
                voice: voice,
                rate: rate,
                language: language,
                mode: mode,
                prefetcher: prefetcher,
                contexts: contexts
            )
            guard token == self.generation else { return }
            self.ensureAhead()
        }
    }

    /// Keeps two sentences in the graph: one audible, one already scheduled.
    /// Called after every enqueue and every boundary, never from a timer.
    private func ensureAhead() {
        guard fetchToken == nil, !sourceExhausted, graph.scheduledSentenceCount < depth else {
            return
        }
        let token = generation
        fetchToken = token
        let translated = narrationMode == .translatedNarration
        if translated, graph.scheduledSentenceCount == 0 { isTranslating = true }

        Task { @MainActor in
            let audio: SynthesisQueue.Audio?
            do {
                audio = try await self.pipeline.step()
            } catch let error as SynthesisQueue.QueueError {
                self.finishFetch(token)
                guard token == self.generation else { return }
                self.isTranslating = false
                switch error {
                case .staleGeneration:
                    return
                case .synthesisFailed(let id, let cause):
                    self.fail(id, cause)
                    return
                }
            } catch {
                self.finishFetch(token)
                guard token == self.generation else { return }
                self.isTranslating = false
                self.fail(self.cursor ?? self.sentences[self.index].id, error)
                return
            }

            self.finishFetch(token)
            guard token == self.generation else { return }
            if translated { self.isTranslating = false }

            guard let audio else {
                self.sourceExhausted = true
                if self.graph.scheduledSentenceCount == 0 {
                    self.finish()
                } else {
                    self.startIfReady()
                }
                return
            }

            var samples = audio.samples
            if self.pendingTrim > 0 {
                let wanted = Int((self.pendingTrim * TTSAudioFormat.sampleRate).rounded())
                let skip = min(max(wanted, 0), max(0, samples.count - 1))
                samples.removeFirst(skip)
                self.pendingTrim = 0
            }
            self.graph.enqueue(samples, sentence: audio.sentence)
            self.ensureAhead()
            self.startIfReady()
        }
    }

    /// Do not let the graph run dry at the first boundary: start only when a
    /// second buffer is already queued, or when that was the whole window.
    private func startIfReady() {
        guard requestedPlaying, graph.state != .playing else { return }
        if stalled {
            guard graph.scheduledSentenceCount > 0 else { return }
            stalled = false
            graph.play()
            state = graph.state == .playing ? .playing : .idle
            return
        }
        guard graph.scheduledSentenceCount >= depth || sourceExhausted else { return }
        graph.play()
        state = graph.state == .playing ? .playing : .idle
    }

    private func finishFetch(_ token: Int) {
        if fetchToken == token {
            fetchToken = nil
        }
    }

    private func boundary(_ next: SentenceID?) {
        let expectedNext = index + 1 < sentences.count ? sentences[index + 1].id : nil
        if let replacement = pendingReplacement {
            pendingReplacement = nil
            if replacement.sentence == expectedNext {
                graph.replaceUpcoming(with: replacement.samples, sentence: replacement.sentence)
                advance(to: replacement.sentence)
                ensureAhead()
                return
            }
        }
        guard let next else {
            if narrationMode == .translatedNarration, !sourceExhausted {
                // Translation is behind. Pause on this boundary instead of
                // speaking the source language under a translated session.
                isTranslating = true
                stalled = true
                if graph.state == .playing { graph.pause() }
                if requestedPlaying { state = .paused }
                return
            }
            finish()
            return
        }
        advance(to: next)
        ensureAhead()
    }
    private func advance(to next: SentenceID) {
        if index + 1 < sentences.count, sentences[index + 1].id == next {
            index += 1
        } else if let position = sentences.firstIndex(where: { $0.id == next }) {
            index = position
        }
        cursor = next
        chapterIndex = next.chapter
        bufferOffset = 0
        pendingTrim = 0
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        requestedPlaying = false
        state = .idle
        cursor = nil
        chapterIndex = sentences.first?.id.chapter ?? 0
        index = 0
        bufferOffset = 0
        pendingTrim = 0
        fetchToken = nil
        pendingReplacement = nil
        isTranslating = false
        stalled = false
        graph.reset()
        onFinished?()
    }

    private func fail(_ id: SentenceID, _ error: Error) {
        requestedPlaying = false
        state = .idle
        fetchToken = nil
        pendingReplacement = nil
        isTranslating = false
        stalled = false
        Task { @MainActor in await self.pipeline.pause() }
        graph.reset()
        onError?(id, error)
    }
}
