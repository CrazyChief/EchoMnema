import AVFoundation
import Combine
import MediaPlayer
import SwiftData
import SwiftUI
import UIKit

/// One narration session for the whole app. The coordinator stays the only
/// writer of the cursor; this controller translates its published state into
/// lock-screen metadata and remote commands, and projects it for the sheet.
@MainActor
final class NowPlayingController: ObservableObject {
    struct ChapterRow: Identifiable, Equatable {
        let id: Int
        let title: String
        let sentenceCount: Int
        let isCurrent: Bool
    }

    struct Snapshot: Equatable {
        var bookID: UUID?
        var title = ""
        var author = ""
        var coverPath: String?
        var coverUpdatedAt: Date = .distantPast
        var chapterTitle = ""
        var chapterNumber = 0
        var chapterCount = 0
        var sentenceIndex = 0
        var sentenceCount = 0
        /// "Page N of M" for the sentence being narrated; empty without pages.
        var pageLabel = ""
        var chapterWordCount = 0
        var cursor: SentenceID?
        var state: PlaybackCoordinator.State = .idle
        var rate: Float = 1
        var voiceName = ""
        var chapters: [ChapterRow] = []
        var isPreparing = false
        var isTranslating = false
        var isTranslatedNarration = false
        var canTranslate = false
        var isFinished = false
        var errorMessage: String?

        var hasSession: Bool { bookID != nil }
        var isPlaying: Bool { state == .playing && !isFinished }
        /// Sentence position inside the current chapter — never elapsed audio.
        var progress: Double {
            if isFinished { return 1 }
            guard sentenceCount > 0 else { return 0 }
            return min(max(Double(sentenceIndex) / Double(sentenceCount), 0), 1)
        }
    }

    @Published private(set) var snapshot = Snapshot()
    /// Non-fatal narration notice, surfaced as a toast by the root and the sheet.
    @Published private(set) var toastMessage: String?
    /// Hides the mini player without touching the session. View state, so a
    /// tab switch keeps it and a relaunch starts with the bar visible.
    @Published private(set) var isMiniPlayerDismissed = false

    func dismissMiniPlayer() { isMiniPlayerDismissed = true }
    func showMiniPlayer() { isMiniPlayerDismissed = false }

    /// Identity of the last active narration. Cursor and sentence offset live in
    /// `ReadingProgress`; this only remembers which book to rehydrate and whether
    /// it was playing or paused when the process went away.
    private enum ActiveSessionKeys {
        static let bookID = "narration.active.bookID"
        static let autoplay = "narration.active.autoplay"
    }

    func dismissToast() { toastMessage = nil }

    struct TranslationSetup {
        let prefetcher: TranslationPrefetcher
        let contexts: [Int: TranslationContext]
    }

    private struct Session {
        let book: Book
        let document: BookDocument
        let context: ModelContext
        let progress: ProgressStore
        let coordinator: PlaybackCoordinator
        var voiceName: String
        let voices: [Voice]
        let engineName: String
        var translationSetup: TranslationSetup?
        var canTranslate: Bool
        var isTranslatedNarration: Bool
    }

    private var session: Session?
    private var pendingStart: (book: Book, context: ModelContext, sentence: SentenceID?, autoplay: Bool)?
    private var cancellables: Set<AnyCancellable> = []
    private var beginToken = 0
    private var artwork: MPMediaItemArtwork?
    private var sessionActivated = false
    private var resumeAfterInterruption = false
    private var commandsConfigured = false
    /// Hosted by the root view on iOS 18; narration translation must share the
    /// same engine instance that owns the session.
    private weak var appleTranslationEngine: TranslationEngine?

    private let configuresSystemIntegration: Bool
    private let audioSession: AVAudioSession?
    private let nowPlayingCenter: MPNowPlayingInfoCenter?
    private let commandCenter: MPRemoteCommandCenter?

    /// Tests pass `false` so several controllers can exist without competing
    /// for the process-wide audio session and remote-command targets.
    init(configuresSystemIntegration: Bool = true) {
        self.configuresSystemIntegration = configuresSystemIntegration
        audioSession = configuresSystemIntegration ? .sharedInstance() : nil
        nowPlayingCenter = configuresSystemIntegration ? .default() : nil
        commandCenter = configuresSystemIntegration ? .shared() : nil
        if configuresSystemIntegration {
            configureRemoteCommands()
            observeSystemAudio()
        }
    }

    /// The root view owns the one Apple translation session host.
    func setAppleTranslationEngine(_ engine: TranslationEngine?) {
        appleTranslationEngine = engine
    }

    // MARK: - Session lifecycle

    func start(book: Book, context: ModelContext, at sentence: SentenceID? = nil, force: Bool = false, autoplay: Bool = true) {
        if !force, snapshot.isPreparing, snapshot.bookID == book.id { return }
        if !force, let session, session.book.id == book.id {
            if session.coordinator.state == .playing { return }
            if snapshot.isFinished { return }
            play()
            return
        }

        beginToken += 1
        let token = beginToken
        teardown(commitProgress: !force)
        isMiniPlayerDismissed = false
        pendingStart = (book, context, sentence, autoplay)
        persistActiveSession(bookID: book.id, autoplay: autoplay)
        snapshot = Snapshot()
        snapshot.bookID = book.id
        snapshot.title = book.title
        snapshot.author = book.author ?? ""
        snapshot.coverPath = book.coverPath
        snapshot.coverUpdatedAt = book.updatedAt
        snapshot.isPreparing = true

        Task { await begin(book: book, context: context, at: sentence, autoplay: autoplay, token: token) }
    }

    /// Rehydrates the last active narration after a cold launch. The bar is part
    /// of `start`, so the same book returns without any demo environment.
    func restoreLastSession(context: ModelContext) {
        guard session == nil, pendingStart == nil, !snapshot.hasSession else { return }
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        guard environment["BOOKREADER_MINI_PLAYER_DEMO"] == nil,
              environment["BOOKREADER_NOW_PLAYING_DEMO"] == nil else { return }
        #endif
        let defaults = UserDefaults.standard
        guard let raw = defaults.string(forKey: ActiveSessionKeys.bookID),
              let bookID = UUID(uuidString: raw) else { return }
        let books = (try? context.fetch(FetchDescriptor<Book>())) ?? []
        guard let book = books.first(where: { $0.id == bookID }) else {
            clearActiveSession()
            return
        }
        start(
            book: book,
            context: context,
            autoplay: defaults.bool(forKey: ActiveSessionKeys.autoplay)
        )
    }

    private func persistActiveSession(bookID: UUID, autoplay: Bool) {
        let defaults = UserDefaults.standard
        defaults.set(bookID.uuidString, forKey: ActiveSessionKeys.bookID)
        defaults.set(autoplay, forKey: ActiveSessionKeys.autoplay)
        // A cold kill may not deliver a background flush; the session must be on
        // disk before the process disappears.
        defaults.synchronize()
    }

    private func persistActiveSession(autoplay: Bool) {
        guard let session else { return }
        persistActiveSession(bookID: session.book.id, autoplay: autoplay)
    }

    private func clearActiveSession() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: ActiveSessionKeys.bookID)
        defaults.removeObject(forKey: ActiveSessionKeys.autoplay)
        defaults.synchronize()
    }

    private func begin(book: Book, context: ModelContext, at sentence: SentenceID?, autoplay: Bool, token: Int) async {
        guard let textPath = resolvedTextPath(for: book, context: context) else {
            fail("This book has no extracted text yet.")
            return
        }

        let document: BookDocument? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: textPath)) else { return nil }
            return try? JSONDecoder().decode(BookDocument.self, from: data)
        }.value

        guard token == beginToken else { return }
        guard let document, !document.chapters.isEmpty else {
            fail("The extracted text could not be read.")
            return
        }

        activateSessionIfNeeded()

        let primary = makeEngine()
        let engine: TTSEngine
        let usedFallback: Bool
        do {
            (engine, usedFallback) = try await Task.detached {
                try await TTSEngineLoader.load(primary) { PiperEngine() }
            }.value
        } catch {
            guard token == beginToken else { return }
            fail("The narration model is not available. Download it in Settings.")
            return
        }

        guard token == beginToken else { return }
        if usedFallback {
            toastMessage = "Supertonic is unavailable here. Using Piper."
        }
        let voices = engine.voices()
        let voice = resolvedVoice(in: voices, for: book)
        guard let voice else {
            fail("No narration voice is installed.")
            return
        }

        let translation = makeTranslationSetup(book: book, document: document, context: context)
        let mode: NarrationPipeline.Mode = translation != nil
            && TranslationDisplayMode.stored(book.settings?.translationDisplayMode) == .translated
            ? .translatedNarration
            : .narration
        let coordinator = PlaybackCoordinator(
            document: document,
            start: sentence ?? resumedSentence(for: book),
            queue: SynthesisQueue(engine: engine, cache: AudioCache()),
            voice: voice.id,
            rate: resolvedRate(for: book),
            language: book.sourceLanguage,
            prefetcher: translation?.prefetcher,
            narrationMode: mode,
            translationContexts: translation?.contexts ?? [:],
            depth: NarrationDefaults.resolvedPrefetchDepth
        )
        adopt(
            coordinator: coordinator,
            book: book,
            document: document,
            context: context,
            voiceName: voice.name,
            voices: voices,
            engineName: type(of: engine).displayName,
            translation: translation
        )
        if autoplay { coordinator.play() }
        refreshSnapshot()
        updateNowPlaying()
        persistActiveSession(bookID: book.id, autoplay: autoplay)
    }

    /// Internal seam: tests attach an offline coordinator without touching the
    /// audio session or loading a model.
    func adopt(
        coordinator: PlaybackCoordinator,
        book: Book,
        document: BookDocument,
        context: ModelContext,
        voiceName: String,
        voices: [Voice] = [],
        engineName: String = "",
        translation: TranslationSetup? = nil
    ) {
        let store = ProgressStore(context: context, book: book)
        session = Session(
            book: book,
            document: document,
            context: context,
            progress: store,
            coordinator: coordinator,
            voiceName: voiceName,
            voices: voices,
            engineName: engineName,
            translationSetup: translation,
            canTranslate: translation != nil,
            isTranslatedNarration: coordinator.narrationMode == .translatedNarration
        )

        cancellables.removeAll()
        coordinator.$state
            .sink { [weak self] _ in
                Task { @MainActor in self?.coordinatorChanged() }
            }
            .store(in: &cancellables)
        coordinator.$cursor
            .sink { [weak self] cursor in
                Task { @MainActor in self?.cursorChanged(cursor) }
            }
            .store(in: &cancellables)
        coordinator.$isTranslating
            .sink { [weak self] _ in
                Task { @MainActor in self?.refreshSnapshot() }
            }
            .store(in: &cancellables)
        coordinator.onFinished = { [weak self] in
            Task { @MainActor in self?.markFinished() }
        }
        coordinator.onError = { [weak self] _, _ in
            Task { @MainActor in self?.fail("Narration stopped because a sentence could not be synthesised.") }
        }
        if let cursor = coordinator.cursor {
            store.record(cursor)
        }

        refreshSnapshot()
        updateNowPlaying()
        loadArtwork()
    }

    var availableVoices: [Voice] { session?.voices ?? [] }
    var selectedVoiceID: String? { session?.coordinator.voice }
    var bookLanguage: String { session?.book.sourceLanguage ?? "en" }
    var engineName: String { session?.engineName ?? "" }

    /// Voice and rate for a new session: the book's stored choice wins, then the
    /// global default, then a voice that matches the book's language.
    private func resolvedVoice(in voices: [Voice], for book: Book) -> Voice? {
        let stored = book.settings?.voiceID
        let global = UserDefaults.standard.string(forKey: NarrationDefaults.voiceKey)
        return voices.first { $0.id == stored }
            ?? voices.first { $0.id == global }
            ?? voices.first { $0.language.hasPrefix(book.sourceLanguage) }
            ?? voices.first
    }
    private func resolvedRate(for book: Book) -> Float {
        let stored = UserDefaults.standard.object(forKey: NarrationDefaults.rateKey) as? Double
        let raw = book.settings?.speakingRate ?? Float(stored ?? Double(NarrationDefaults.rate))
        return min(max(raw, NarrationDefaults.rateRange.lowerBound), NarrationDefaults.rateRange.upperBound)
    }
    private func bookSettings(for book: Book, context: ModelContext) -> BookSettings {
        if let settings = book.settings { return settings }
        let settings = BookSettings()
        context.insert(settings)
        book.settings = settings
        return settings
    }
    private func resumedSentence(for book: Book) -> SentenceID? {
        ReadingPosition(book: book)?.sentenceID
    }

    /// The app container UUID can change across reinstall/update. The book's
    /// extracted text stays under `Books/<book.id>/text.json`, so prefer the
    /// live location when the stored absolute path no longer exists.
    private func resolvedTextPath(for book: Book, context: ModelContext) -> String? {
        guard let stored = book.textPath else { return nil }
        if FileManager.default.fileExists(atPath: stored) { return stored }
        let candidate = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Books/\(book.id)/text.json")
        guard FileManager.default.fileExists(atPath: candidate.path) else { return stored }
        book.textPath = candidate.path
        try? context.save()
        return candidate.path
    }

    private func makeEngine() -> TTSEngine {
        #if DEBUG
        if ProcessInfo.processInfo.environment["BOOKREADER_FAKE_TTS"] != nil {
            return FakeTTSEngine()
        }
        #endif
        return SupertonicEngine()
    }

    private func teardown(commitProgress: Bool = true) {
        cancellables.removeAll()
        if let session {
            if commitProgress {
                session.progress.commit(audioOffset: session.coordinator.currentOffset)
            }
            session.coordinator.pause()
        }
        session?.coordinator.onFinished = nil
        session?.coordinator.onError = nil
        session = nil
        pendingStart = nil
        artwork = nil
        resumeAfterInterruption = false
        nowPlayingCenter?.nowPlayingInfo = nil
    }

    /// Stop and release the audio session. Normal pause keeps it active.
    func stop() {
        beginToken += 1
        teardown()
        clearActiveSession()
        snapshot = Snapshot()
        if sessionActivated {
            try? audioSession?.setActive(false, options: .notifyOthersOnDeactivation)
            sessionActivated = false
        }
    }

    // MARK: - Transport

    func play() {
        if snapshot.isFinished {
            restart()
            return
        }
        guard let coordinator = session?.coordinator else {
            if let pendingStart {
                start(
                    book: pendingStart.book,
                    context: pendingStart.context,
                    at: pendingStart.sentence,
                    force: true
                )
            }
            return
        }
        if coordinator.state == .playing { return }
        activateSessionIfNeeded()
        coordinator.play()
        refreshSnapshot()
        updateNowPlaying()
        persistActiveSession(autoplay: true)
    }

    func pause() {
        guard let session else { return }
        session.progress.commit(audioOffset: session.coordinator.currentOffset)
        session.coordinator.pause()
        refreshSnapshot()
        updateNowPlaying()
        persistActiveSession(autoplay: false)
    }

    func toggle() {
        snapshot.isPlaying ? pause() : play()
    }

    func nextSentence() {
        session?.coordinator.nextSentence()
        refreshSnapshot()
    }

    func previousSentence() {
        session?.coordinator.previousSentence()
        refreshSnapshot()
    }

    func setRate(_ rate: Float) {
        guard let session else { return }
        let clamped = min(max(rate, NarrationDefaults.rateRange.lowerBound), NarrationDefaults.rateRange.upperBound)
        session.coordinator.setRate(clamped)
        bookSettings(for: session.book, context: session.context).speakingRate = clamped
        try? session.context.save()
        refreshSnapshot()
        updateNowPlaying()
    }
    func setVoice(_ voice: Voice) {
        guard let session, session.voices.contains(where: { $0.id == voice.id }) else { return }
        session.coordinator.setVoice(voice.id)
        self.session?.voiceName = voice.name
        bookSettings(for: session.book, context: session.context).voiceID = voice.id
        try? session.context.save()
        refreshSnapshot()
        updateNowPlaying()
    }

    // MARK: - Translation in the narration

    /// The reader's translate switch and the player row both land here: when
    /// the book narrates the translation, turning it off restarts the sentence
    /// in the source language instead of switching mid-sentence.
    func translationSettingChanged(for bookID: UUID) {
        guard var session, session.book.id == bookID else { return }
        let settings = session.book.settings
        let enabled = TranslationDefaults.effectiveEngine(settings) != nil
        let translatedDisplay = TranslationDisplayMode.stored(settings?.translationDisplayMode) == .translated
        let setup = enabled
            ? makeTranslationSetup(book: session.book, document: session.document, context: session.context)
            : nil
        session.translationSetup = setup
        session.canTranslate = setup != nil
        let translate = enabled && translatedDisplay && setup != nil
        session.isTranslatedNarration = translate
        session.coordinator.setNarrationMode(
            translate ? .translatedNarration : .narration,
            prefetcher: setup?.prefetcher,
            contexts: setup?.contexts ?? [:]
        )
        self.session = session
        refreshSnapshot()
        updateNowPlaying()
    }

    /// The Now Playing row is the same switch, without leaving the session.
    func toggleTranslation() {
        guard let session else { return }
        let settings = bookSettings(for: session.book, context: session.context)
        if session.isTranslatedNarration {
            settings.translationEngine = "off"
        } else {
            if TranslationDefaults.effectiveEngine(settings) == nil {
                settings.translationEngine = "apple"
            }
            settings.translationDisplayMode = TranslationDisplayMode.translated.rawValue
        }
        try? session.context.save()
        translationSettingChanged(for: session.book.id)
    }

    private func makeTranslationSetup(
        book: Book,
        document: BookDocument,
        context: ModelContext
    ) -> TranslationSetup? {
        guard TranslationDefaults.effectiveEngine(book.settings) != nil else { return nil }
        let modelID = book.settings?.ttsModelID
            ?? UserDefaults.standard.string(forKey: "models.active.tts")
            ?? "supertonic-3"
        let options = TranslationTargets.available(
            sourceLanguage: book.sourceLanguage,
            ttsModelID: modelID
        )
        guard !options.isEmpty else {
            toastMessage = "The active voice cannot speak a translation of this book."
            return nil
        }
        let target = TranslationDefaults.resolvedTarget(
            book.settings?.targetLanguage,
            sourceLanguage: book.sourceLanguage,
            options: options
        )
        guard let engine = resolveTranslationEngine(book: book, context: context) else { return nil }

        let base = TranslationContext(
            sourceLanguage: book.sourceLanguage,
            targetLanguage: target,
            bookTitle: book.title,
            bookAuthor: book.author,
            extraPrompt: TranslationDefaults.effectivePrompt(book.settings)
        )
        var contexts: [Int: TranslationContext] = [:]
        for chapter in document.chapters {
            var item = base
            item.chapterTitle = chapter.title
            contexts[chapter.index] = item
        }
        return TranslationSetup(
            prefetcher: TranslationPrefetcher(engine: engine, cache: TranslationCache()),
            contexts: contexts
        )
    }

    private func resolveTranslationEngine(book: Book, context: ModelContext) -> TranslationEngine? {
        guard let id = TranslationDefaults.effectiveEngine(book.settings),
              TranslationEngineSupport.isEnabled(id) else { return nil }

        #if DEBUG
        if ProcessInfo.processInfo.environment["BOOKREADER_FAKE_TRANSLATION"] != nil {
            return FakeNarrationTranslationEngine()
        }
        #endif

        if id == "apple" {
            guard #available(iOS 18.0, *), let engine = appleTranslationEngine else {
                toastMessage = "Apple translation is not available on this device."
                return nil
            }
            return engine
        }

        guard id.hasPrefix("qwen3"),
              let installed = try? context.fetch(
                  FetchDescriptor<InstalledModel>(predicate: #Predicate { $0.id == id })
              ).first,
              let url = Bundle.main.url(forResource: "models", withExtension: "json"),
              let manifest = try? ModelManifest.load(from: url),
              let model = manifest.model(id: id)
        else {
            toastMessage = "The translation model is not installed."
            return nil
        }
        return LlamaTranslationEngine(model: model, installed: installed)
    }
    func nextChapter() {
        session?.coordinator.nextChapter()
        refreshSnapshot()
    }

    func previousChapter() {
        session?.coordinator.previousChapter()
        refreshSnapshot()
    }

    func seek(to sentence: SentenceID) {
        session?.coordinator.seek(to: sentence)
        refreshSnapshot()
    }

    func seek(toChapter chapterIndex: Int) {
        guard let session,
              let chapter = session.document.chapters.first(where: { $0.index == chapterIndex }),
              let first = chapter.paragraphs.lazy.flatMap(\.sentences).first
        else { return }
        seek(to: first.id)
    }

    func restart() {
        guard let session else { return }
        let book = session.book
        let context = session.context
        session.progress.reset()
        start(book: book, context: context, at: nil, force: true)
    }

    func commitProgress() {
        guard let session else { return }
        session.progress.commit(audioOffset: session.coordinator.currentOffset)
    }

    // MARK: - State projection

    private func cursorChanged(_ cursor: SentenceID?) {
        guard let session, let cursor else { return }
        session.progress.record(cursor)
        refreshSnapshot()
        // Cheap lock-screen fields only: the artwork image is already cached.
        updateNowPlaying()
    }

    private func coordinatorChanged() {
        refreshSnapshot()
        updateNowPlaying()
    }

    private func markFinished() {
        session?.progress.finish()
        clearActiveSession()
        refreshSnapshot()
        snapshot.isFinished = true
        updateNowPlaying()
        if sessionActivated {
            try? audioSession?.setActive(false, options: .notifyOthersOnDeactivation)
            sessionActivated = false
        }
    }

    private func fail(_ message: String) {
        clearActiveSession()
        session?.coordinator.pause()
        snapshot.isPreparing = false
        snapshot.errorMessage = message
        refreshSnapshot()
        updateNowPlaying()
    }

    private func refreshSnapshot() {
        guard let session else { return }
        let coordinator = session.coordinator
        let chapters = session.document.chapters.sorted { $0.index < $1.index }
        let cursor = coordinator.cursor ?? firstSentence(in: chapters)

        let chapterPosition = cursor.flatMap { id in
            chapters.firstIndex { $0.index == id.chapter }
        } ?? 0
        let chapter = chapters.indices.contains(chapterPosition) ? chapters[chapterPosition] : nil
        let sentences = chapter?.paragraphs.flatMap(\.sentences) ?? []

        var next = Snapshot()
        next.bookID = session.book.id
        next.title = session.book.title
        next.author = session.book.author ?? ""
        next.coverPath = session.book.coverPath
        next.coverUpdatedAt = session.book.updatedAt
        next.chapterTitle = chapter?.title ?? (chapter.map { "Chapter \($0.index + 1)" } ?? "")
        next.chapterNumber = chapters.isEmpty ? 0 : chapterPosition + 1
        next.chapterCount = chapters.count
        next.sentenceIndex = cursor?.index ?? 0
        next.sentenceCount = sentences.count
        next.pageLabel = session.document.pageLabel(
            for: cursor,
            language: session.book.sourceLanguage
        ) ?? ""
        next.chapterWordCount = session.book.chapters
            .first { $0.index == chapter?.index }?.wordCount ?? 0
        next.cursor = cursor
        next.state = coordinator.state
        next.rate = coordinator.rate
        next.voiceName = session.voiceName
        next.chapters = chapters.map { item in
            ChapterRow(
                id: item.index,
                title: item.title ?? "Chapter \(item.index + 1)",
                sentenceCount: item.paragraphs.reduce(0) { $0 + $1.sentences.count },
                isCurrent: item.index == chapter?.index
            )
        }
        next.isPreparing = false
        next.isTranslating = coordinator.isTranslating
        next.isTranslatedNarration = session.isTranslatedNarration
        next.canTranslate = session.canTranslate
        next.isFinished = snapshot.isFinished
        next.errorMessage = snapshot.errorMessage
        snapshot = next
    }

    private func firstSentence(in chapters: [BookDocument.Chapter]) -> SentenceID? {
        chapters.lazy.flatMap(\.paragraphs).first?.sentences.first?.id
    }

    // MARK: - Now Playing metadata

    /// Exposed for tests: the same dictionary handed to `MPNowPlayingInfoCenter`.
    func makeNowPlayingInfo() -> [String: Any] {
        let snap = snapshot
        guard snap.hasSession else { return [:] }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: snap.title,
            MPMediaItemPropertyAlbumTitle: snap.chapterTitle,
            MPNowPlayingInfoPropertyChapterNumber: snap.chapterNumber,
            MPNowPlayingInfoPropertyChapterCount: snap.chapterCount,
            // Sentence position is the honest chapter unit until the whole
            // chapter has been synthesised.
            MPNowPlayingInfoPropertyPlaybackProgress: snap.progress,
            MPNowPlayingInfoPropertyPlaybackRate: snap.isPlaying ? Double(snap.rate) : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(snap.rate),
            MPNowPlayingInfoPropertyIsLiveStream: false,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyExternalContentIdentifier: snap.bookID?.uuidString ?? "",
        ]
        // 150 words/minute is the same stated estimate as the book detail
        // screen. It is chapter-scoped so lock screen never claims whole-book
        // elapsed audio.
        let chapterSeconds = Double(snap.chapterWordCount) / 150 * 60 / Double(max(snap.rate, 0.01))
        if chapterSeconds > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = chapterSeconds
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = snap.progress * chapterSeconds
        }
        if !snap.author.isEmpty {
            info[MPMediaItemPropertyArtist] = snap.author
        }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }
        return info
    }

    private func updateNowPlaying() {
        guard let center = nowPlayingCenter else { return }
        if !snapshot.hasSession {
            center.nowPlayingInfo = nil
            return
        }
        center.nowPlayingInfo = makeNowPlayingInfo()
        #if os(iOS)
        center.playbackState = snapshot.isPlaying ? .playing : .paused
        #endif
    }

    private func loadArtwork() {
        guard let session, let path = session.book.coverPath else { return }
        let book = session.book
        Task { [weak self] in
            let image = await ThumbnailCache.shared.thumbnail(
                for: book.id,
                coverPath: path,
                updatedAt: book.updatedAt,
                maxPixelSize: 600
            )
            guard let self, let image else { return }
            self.artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            self.updateNowPlaying()
        }
    }

    // MARK: - Audio session and system events

    private func activateSessionIfNeeded() {
        guard configuresSystemIntegration, !sessionActivated, let audioSession else { return }
        do {
            try audioSession.setCategory(.playback, mode: .spokenAudio)
            try audioSession.setActive(true)
            sessionActivated = true
        } catch {
            // The graph can still render; only lock-screen/background behaviour
            // is lost, and the sheet reports it through the same error surface.
            snapshot.errorMessage = "Audio could not take over the device session."
        }
    }

    private func observeSystemAudio() {
        let center = NotificationCenter.default
        center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw)
            else { return }
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            Task { @MainActor in self?.handleInterruption(type, options: options) }
        }
        center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
            else { return }
            Task { @MainActor in self?.handleRouteChange(reason) }
        }
    }

    /// Pause on `.began`; resume on `.ended` only when the system says we may.
    func handleInterruption(
        _ type: AVAudioSession.InterruptionType,
        options: AVAudioSession.InterruptionOptions
    ) {
        switch type {
        case .began:
            resumeAfterInterruption = snapshot.isPlaying
            sessionActivated = false
            pause()
        case .ended:
            if resumeAfterInterruption, options.contains(.shouldResume) {
                play()
            }
            resumeAfterInterruption = false
        @unknown default:
            break
        }
    }

    /// Headphones unplugged: pause instead of switching to the loudspeaker.
    func handleRouteChange(_ reason: AVAudioSession.RouteChangeReason) {
        guard reason == .oldDeviceUnavailable else { return }
        pause()
    }

    // MARK: - Remote commands

    private func configureRemoteCommands() {
        guard let center = commandCenter, !commandsConfigured else { return }
        commandsConfigured = true

        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remotePlay() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remotePause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remoteToggle() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remoteNext() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remotePrevious() }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [1]
        center.skipForwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remoteNext() }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [1]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.remotePrevious() }
            return .success
        }
        center.changePlaybackPositionCommand.isEnabled = false
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.skipForwardCommand.isEnabled = true
        center.skipBackwardCommand.isEnabled = true
    }

    /// Handlers are internal so the mapping is testable without the process-wide
    /// command center.
    func remotePlay() { play() }
    func remotePause() { pause() }
    func remoteToggle() { toggle() }
    func remoteNext() { nextSentence() }
    func remotePrevious() { previousSentence() }
}

#if DEBUG
/// Simulator translation stand-in for the narration evidence path.
private final class FakeNarrationTranslationEngine: TranslationEngine {
    nonisolated static let engineID = "fake-narration"
    nonisolated static let maxContextSentences = 0

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        sentences.map { sentence in
            context.targetLanguage == "uk"
                ? "Переклад: \(sentence.text)"
                : "Translation: \(sentence.text)"
        }
    }
}
#endif
