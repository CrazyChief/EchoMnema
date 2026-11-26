import SwiftData
import SwiftUI
#if DEBUG
import AVFoundation
#endif

/// A chapter as read prose: every sentence is its own tappable, highlightable view.
struct ReaderView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var nowPlaying: NowPlayingController

    let book: Book
    /// Sentence to open at; nil opens at the chapter start.
    let startAt: SentenceID?
    /// Spoken sentence supplied by playback in T027.
    let activeSentence: SentenceID?
    /// Whether playback is running; a paused sentence does not offer Follow.
    let isPlaying: Bool
    /// Position inside the active sentence, supplied by the playback timeline.
    let audioOffset: TimeInterval
    let onSeek: (SentenceID) -> Void

    @State private var document: BookDocument?
    @State private var loadFailed = false
    @State private var chapterIndex: Int?
    @State private var tappedSentence: SentenceID?
    @State private var didScrollToInitial = false
    @State private var showingChapters = false
    @State private var showingBookSettings = false
    @State private var showingTypography = false
    @State private var showingTranslationSettings = false
    @State private var showingPromptWarning = false
    /// Hosts Apple's translation session for this reader, when iOS 18 allows it.
    @StateObject private var appleTranslation = AppleTranslationBridge()
    /// Translations keyed by the original sentence, so identity survives mode changes.
    @State private var translations: [SentenceID: String] = [:]
    @State private var translationError: String?
    @State private var translationRevision = 0
    @State private var translationEngine: TranslationEngine?
    @State private var translationEngineID: String?
    @State private var tappedTranslation: SentenceID?
    /// Sentence to put back on the reading line after a typography change.
    @State private var layoutAnchor: SentenceID?
    /// Bumped on every commit so the restore task reruns even for the same sentence.
    @State private var layoutToken = 0
    @AppStorage(FLXReading.Defaults.sizeKey) private var defaultReadingSize = Double(FLXReading.defaultSize)
    @AppStorage(FLXReading.Defaults.lineHeightKey) private var defaultReadingLineHeight = Double(FLXReading.lineHeightFactor)
    @AppStorage(FLXReading.Defaults.fontKey) private var defaultReadingFont = FLXReadingFont.serif.rawValue
    /// Bumped on every chapter pick so re-picking the same chapter still scrolls.
    @State private var scrollToken = 0
    @State private var highlight = HighlightController()
    /// Sentence the viewport must catch up with once its paragraph exists.
    @State private var followTarget: SentenceID?
    /// A far jump must build its lazy paragraph before the final 35 % scroll.
    @State private var followNeedsReveal = false
    /// Created once when the document loads; it owns the saved reading cursor.
    @State private var progressStore: ProgressStore?
    #if DEBUG
    /// Spoken-boundary driver for read-along evidence; playback lands in T036.
    @State private var demoSentence: SentenceID?
    @State private var demoPlaying = false
    @State private var demoOffset: TimeInterval = 0
    @State private var audioHarness: FollowAudioHarness?
    #endif

    private static let chapterTopID = "reader-chapter-top"

    init(
        book: Book,
        startAt: SentenceID? = nil,
        activeSentence: SentenceID? = nil,
        isPlaying: Bool = false,
        audioOffset: TimeInterval = 0,
        onSeek: @escaping (SentenceID) -> Void = { _ in }
    ) {
        self.book = book
        self.startAt = startAt
        self.activeSentence = activeSentence
        self.isPlaying = isPlaying
        self.audioOffset = audioOffset
        self.onSeek = onSeek
    }

    var body: some View {
        appleTranslation.host(readerBody)
    }

    private var readerBody: some View {
        Group {
            if let document {
                if let chapter = activeChapter(in: document) {
                    if isPaginated {
                        paginatedContent(chapter, document: document)
                    } else {
                        chapterContent(chapter)
                    }
                } else {
                    failure
                }
            } else if loadFailed {
                failure
            } else {
                loading
            }
        }
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Button {
                    showingChapters = true
                } label: {
                    VStack(spacing: FLXSpacing.none) {
                        Text(chapterTitle)
                            .flxFont(.headline)
                            .foregroundStyle(theme.colors.foreground)
                            .lineLimit(1)
                        if let pageLabel, !isPaginated {
                            Text(pageLabel)
                                .flxFont(.caption2)
                                .foregroundStyle(theme.colors.mutedForeground)
                        }
                    }
                }
                .disabled(document == nil)
                .accessibilityHint("Opens the chapter list")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                typographyButton
                overflowMenu
            }
        }
        .flxSheet(isPresented: $showingChapters) {
            ChapterListSheet(book: book, currentChapter: chapterIndex ?? 0) { index in
                jump(to: index)
            }
        }
        .flxSheet(isPresented: $showingTypography) {
            typographySheet
        }
        .flxSheet(isPresented: $showingTranslationSettings) {
            translationSettingsSheet
        }
        .flxToast(
            "Instructions changed",
            systemImage: "arrow.triangle.2.circlepath",
            isPresented: $showingPromptWarning,
            message: "Translations are being rebuilt from your current sentence."
        )
        .navigationDestination(isPresented: $showingBookSettings) {
            BookDetailView(book: book)
        }
        .task(id: book.textPath) { await load() }
        .task(id: translationTaskID) { await translateChapterIfNeeded() }
        // A boundary persists at once, so even a swipe-up kill keeps the
        // sentence. Pause and background re-commit the same cursor.
        .onChange(of: spokenSentence) { previous, sentence in
            if let sentence, displayMode != .original, sentence != tappedSentence {
                // Playback owns the cursor again; the display window follows it.
                tappedSentence = nil
            }
            if let sentence {
                progressStore?.record(sentence)
            } else if let previous, isLastSentence(previous) {
                progressStore?.finish()
            }
        }
        .onChange(of: playing) { _, isPlaying in
            if !isPlaying { progressStore?.commit(audioOffset: currentAudioOffset) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { progressStore?.commit(audioOffset: currentAudioOffset) }
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.environment["BOOKREADER_SHOW_CHAPTERS"] != nil {
                showingChapters = true
            }
            if ProcessInfo.processInfo.environment["BOOKREADER_TRANSLATION_PROMPT_DEMO"] != nil {
                Task { await runTranslationPromptWarningDemo() }
            }
            if ProcessInfo.processInfo.environment["BOOKREADER_TRANSLATION_DISPLAY_DEMO"] != nil {
                runTranslationDisplayDemo()
            }
        }
        #endif
    }

    // MARK: Toolbar

    private var typographyButton: some View {
        Button {
            showingTypography = true
        } label: {
            Text("Aa")
                .flxFont(.headline)
                .foregroundStyle(theme.colors.foreground)
        }
        .accessibilityLabel("Typography")
        .accessibilityHint("Adjust size, line height and font for this book")
        .disabled(document == nil)
    }

    private var typographySheet: some View {
        TypographySheet(
            size: readingSizeValue,
            lineHeight: readingLineHeight,
            family: readingFont,
            previewText: previewParagraph,
            onCommit: applyTypography
        )
    }

    /// One real paragraph, so the preview uses this book's language and width.
    private var previewParagraph: String {
        guard let document,
              let chapter = activeChapter(in: document),
              let paragraph = chapter.paragraphs.first else {
            return "Adjust the text until the page feels right."
        }
        return paragraph.sentences.prefix(2).map(\.text).joined(separator: " ")
    }

    private var overflowMenu: some View {
        Menu {
            Button {
                showingBookSettings = true
            } label: {
                Label("Book settings", systemImage: "slider.horizontal.3")
            }

            if translateEnabled.wrappedValue {
                Button {
                    showingTranslationSettings = true
                } label: {
                    Label("Translation settings", systemImage: "text.bubble")
                }
            }

            Toggle("Translate while reading", isOn: translateEnabled)

            Toggle(isOn: paginated) {
                Label("Paginated pages", systemImage: "book.pages")
            }
        } label: {
            Image(systemName: "ellipsis")
                .flxFont(.body)
                .foregroundStyle(theme.colors.foreground)
        }
        .accessibilityLabel("More")
    }

    /// Continuous stays the default for a book that never opted in.
    private var isPaginated: Bool {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["BOOKREADER_READING_MODE"] {
            return ReadingMode.stored(raw) == .paginated
        }
        #endif
        return ReadingMode.stored(book.settings?.readingMode) == .paginated
    }

    private var paginated: Binding<Bool> {
        Binding(
            get: { isPaginated },
            set: { enabled in
                let settings = book.settings ?? makeSettings()
                settings.readingMode = enabled
                    ? ReadingMode.paginated.rawValue
                    : ReadingMode.continuous.rawValue
                try? modelContext.save()
            }
        )
    }

    /// The translate switch is persisted with the book now; the engines land in T039–T045.
    private var translateEnabled: Binding<Bool> {
        Binding(
            get: { TranslationDefaults.effectiveEngine(book.settings) != nil },
            set: { enabled in
                if let settings = book.settings {
                    settings.translationEngine = enabled
                        ? (TranslationDefaults.globalEngine() ?? "apple")
                        : "off"
                } else if enabled {
                    let settings = BookSettings(
                        translationEngine: TranslationDefaults.globalEngine() ?? "apple"
                    )
                    modelContext.insert(settings)
                    book.settings = settings
                }
                try? modelContext.save()
                translations.removeAll()
                nowPlaying.translationSettingChanged(for: book.id)
            }
        )
    }

    /// Qwen3 is the only engine that takes a prompt today; Apple's framework
    /// ignores extra instructions.
    private var translationSupportsPrompt: Bool {
        TranslationEngineSupport.supportsPrompt(TranslationDefaults.effectiveEngine(book.settings))
    }

    private var displayMode: TranslationDisplayMode {
        TranslationDisplayMode.stored(book.settings?.translationDisplayMode)
    }

    private var translationEnabled: Bool {
        TranslationDefaults.effectiveEngine(book.settings) != nil
    }

    /// The book's narration model wins; otherwise the registry's active TTS
    /// model. Supertonic is the primary narrator when nothing is installed.
    private var activeTTSModelID: String? {
        book.settings?.ttsModelID
            ?? UserDefaults.standard.string(forKey: "models.active.tts")
            ?? "supertonic-3"
    }

    private var targetOptions: [String] {
        TranslationTargets.available(
            sourceLanguage: book.sourceLanguage,
            ttsModelID: activeTTSModelID
        )
    }

    private var targetLanguage: String {
        TranslationDefaults.resolvedTarget(
            book.settings?.targetLanguage,
            sourceLanguage: book.sourceLanguage,
            options: targetOptions
        )
    }

    /// The sentence the translated window starts from. A tap is the most
    /// recent cursor; playback clears it as soon as it reads the next sentence.
    /// On a fresh open the saved reading position is the only cursor there is.
    private var translationCursor: SentenceID? {
        guard let document, let chapter = activeChapter(in: document) else { return nil }
        if let tappedSentence, tappedSentence.chapter == chapter.index {
            return tappedSentence
        }
        if let spokenSentence, spokenSentence.chapter == chapter.index {
            return spokenSentence
        }
        return startAt.flatMap { $0.chapter == chapter.index ? $0 : nil }
    }

    /// Changing the cursor re-arms the window; changing the chapter, mode,
    /// engine, target or prompt restarts it. A plain scroll does neither.
    private var translationTaskID: String {
        [
            String(chapterIndex ?? -1),
            displayMode.rawValue,
            TranslationDefaults.effectiveEngine(book.settings) ?? "off",
            targetLanguage,
            TranslationDefaults.effectivePrompt(book.settings),
            String(translationRevision),
            "\(translationCursor?.chapter ?? -1):\(translationCursor?.index ?? -1)"
        ].joined(separator: "|")
    }

    private var translationSettingsSheet: some View {
        TranslationSettingsSheet(
            mode: displayMode,
            target: targetLanguage,
            prompt: TranslationDefaults.effectivePrompt(book.settings),
            targetOptions: targetOptions,
            supportsPrompt: translationSupportsPrompt,
            voiceName: TranslationTargets.voiceName(activeTTSModelID),
            onSave: saveTranslationSettings
        )
    }

    private func saveTranslationSettings(
        _ mode: TranslationDisplayMode,
        _ target: String,
        _ prompt: String
    ) {
        let settings = book.settings ?? makeSettings()
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let promptChanged = TranslationDefaults.effectivePrompt(settings) != trimmed
        let targetChanged = TranslationDefaults.resolvedTarget(
            settings.targetLanguage,
            sourceLanguage: book.sourceLanguage,
            options: targetOptions
        ) != target

        settings.translationDisplayMode = mode.rawValue
        if targetChanged { settings.targetLanguage = target }
        if promptChanged { settings.extraPrompt = trimmed }
        try? modelContext.save()
        nowPlaying.translationSettingChanged(for: book.id)
        if targetChanged { translations.removeAll() }
        translationRevision += 1

        if promptChanged {
            // Old-prompt text must not linger outside the rebuilt window.
            translations.removeAll()
            invalidateTranslations(settings)
        }
    }

    private func saveTranslationPrompt(_ prompt: String) {
        let settings = book.settings ?? makeSettings()
        settings.extraPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        try? modelContext.save()
        translations.removeAll()
        translationRevision += 1
        invalidateTranslations(settings)
    }

    /// Drop translations built under the old style note so the next window is
    /// rebuilt, then name the rebuild in a toast when anything was dropped.
    private func invalidateTranslations(_ settings: BookSettings) {
        guard TranslationEngineSupport.supportsPrompt(TranslationDefaults.effectiveEngine(settings)) else { return }
        let context = TranslationContext(
            sourceLanguage: book.sourceLanguage,
            targetLanguage: settings.targetLanguage ?? targetLanguage,
            extraPrompt: TranslationDefaults.effectivePrompt(settings)
        )
        let hash = TranslationPrompt.promptHash(
            engineID: LlamaTranslationEngine.engineID,
            context: context
        )
        Task {
            let dropped = await TranslationCache().invalidate(promptHash: hash, bookID: book.id)
            guard dropped > 0 else { return }
            showingPromptWarning = true
        }
    }

    private func applyTypography(_ size: CGFloat, _ lineHeight: CGFloat, _ family: FLXReadingFont) {
        let settings = book.settings ?? makeSettings()
        settings.readingSize = Double(size)
        settings.readingLineHeight = Double(lineHeight)
        settings.readingFont = family.rawValue
        try? modelContext.save()

        defaultReadingSize = Double(size)
        defaultReadingLineHeight = Double(lineHeight)
        defaultReadingFont = family.rawValue
        layoutAnchor = spokenSentence ?? tappedSentence
        layoutToken += 1
    }

    private func makeSettings() -> BookSettings {
        let settings = BookSettings()
        modelContext.insert(settings)
        book.settings = settings
        return settings
    }

    // MARK: Translation

    /// The reader translates the sentence on the reading line plus the next
    /// two. A PDF imports as one chapter, so a chapter-wide loop would start
    /// translating the whole book. The window re-arms whenever the cursor
    /// advances; sentences outside it show their placeholder until reached.
    @MainActor
    private func translateChapterIfNeeded() async {
        translationError = nil
        guard translationEnabled,
              displayMode != .original,
              let document,
              let chapter = activeChapter(in: document) else { return }
        guard !targetOptions.isEmpty else {
            translationError = "The active voice cannot speak any language this book can translate into."
            print("T058 window skipped target_options=0 source=\(book.sourceLanguage)")
            return
        }

        let sentences = chapter.paragraphs.flatMap(\.sentences)
        guard let first = sentences.first else { return }

        let engine: TranslationEngine
        do {
            engine = try resolvedTranslationEngine()
        } catch {
            translationError = error.localizedDescription
            return
        }

        let start = translationCursor ?? first.id
        let startIndex = sentences.firstIndex { $0.id == start } ?? 0
        let end = min(startIndex + TranslationPrefetcher.displayWindowAhead + 1, sentences.count)
        let window = sentences[startIndex..<end]

        let prefetcher = TranslationPrefetcher(
            engine: engine,
            cache: TranslationCache(),
            lookahead: TranslationPrefetcher.displayWindowAhead
        )
        await prefetcher.start(sentences, at: start, context: translationContext(chapter))
        print(
            "T058 window arm chapter=\(chapter.index) start=\(start.chapter):\(start.index) "
                + "count=\(window.count) chapter_sentences=\(sentences.count)"
        )

        do {
            for (offset, sentence) in window.enumerated() {
                try Task.checkCancellation()
                let text = offset == 0
                    ? try await prefetcher.awaitNext(sentence.id)
                    : try await prefetcher.awaitWindow(sentence.id)
                try Task.checkCancellation()
                translations[sentence.id] = text
            }
        } catch is CancellationError {
            await prefetcher.cancel()
        } catch {
            print("T058 window failed error=\(error.localizedDescription)")
            translationError = error.localizedDescription
            await prefetcher.cancel()
        }
    }

    /// Original-with-tap-to-translate: one engine call for the tapped sentence,
    /// cached under the same keys the prefetcher uses.
    @MainActor
    private func translateTapped(_ id: SentenceID) {
        guard displayMode == .original,
              translationEnabled,
              !targetOptions.isEmpty,
              translations[id] == nil,
              tappedTranslation != id,
              let document,
              let sentence = document.sentence(at: id) else { return }
        tappedTranslation = id
        translationError = nil
        Task { @MainActor in
            defer { tappedTranslation = nil }
            do {
                translations[id] = try await translateOne(sentence)
            } catch is CancellationError {
                return
            } catch {
                translationError = error.localizedDescription
            }
        }
    }

    @MainActor
    private func translateOne(_ sentence: Sentence) async throws -> String {
        let engine = try resolvedTranslationEngine()
        let chapter = document?.chapters.first { $0.index == sentence.id.chapter }
        let context = translationContext(chapter)
        let engineID = type(of: engine).engineID
        let promptHash = type(of: engine).supportsPrompt
            ? TranslationPrompt.promptHash(engineID: engineID, context: context)
            : ""
        let cache = TranslationCache()
        let key = TranslationCache.key(
            text: sentence.text,
            engineID: engineID,
            targetLanguage: context.targetLanguage,
            promptHash: promptHash
        )
        if let cached = await cache.get(key, bookID: book.id) { return cached }

        let texts = try await engine.translate([sentence], context: context)
        guard let text = texts.first, !text.isEmpty else {
            throw ReaderTranslationError.emptyTranslation
        }
        await cache.put(
            key,
            text: text,
            bookID: book.id,
            chapter: sentence.id.chapter,
            promptHash: promptHash
        )
        return text
    }

    private func translationContext(_ chapter: BookDocument.Chapter?) -> TranslationContext {
        TranslationContext(
            sourceLanguage: book.sourceLanguage,
            targetLanguage: targetLanguage,
            chapterTitle: chapter?.title,
            bookTitle: book.title,
            bookAuthor: book.author,
            extraPrompt: TranslationDefaults.effectivePrompt(book.settings)
        )
    }

    @MainActor
    private func resolvedTranslationEngine() throws -> TranslationEngine {
        #if DEBUG
        if ProcessInfo.processInfo.environment["BOOKREADER_FAKE_TRANSLATION"] != nil {
            return FakeReaderTranslationEngine()
        }
        #endif

        guard let id = TranslationDefaults.effectiveEngine(book.settings),
              TranslationEngineSupport.isEnabled(id) else {
            throw ReaderTranslationError.engineOff
        }

        if id == "apple" {
            guard let engine = appleTranslation.engine else {
                throw ReaderTranslationError.requiresIOS18
            }
            return engine
        }

        if id.hasPrefix("qwen3") {
            if translationEngineID == id, let translationEngine { return translationEngine }
            let installed = try modelContext.fetch(
                FetchDescriptor<InstalledModel>(predicate: #Predicate { $0.id == id })
            ).first
            guard let installed else { throw ReaderTranslationError.modelMissing(id) }
            guard let url = Bundle.main.url(forResource: "models", withExtension: "json"),
                  let manifest = try? ModelManifest.load(from: url),
                  let model = manifest.model(id: id) else {
                throw ReaderTranslationError.manifestMissing
            }
            let engine = LlamaTranslationEngine(model: model, installed: installed)
            translationEngine = engine
            translationEngineID = id
            return engine
        }

        throw ReaderTranslationError.unsupportedEngine(id)
    }

    // MARK: Chapter content

    private func paginatedContent(_ chapter: BookDocument.Chapter, document: BookDocument) -> some View {
        let chapters = sortedChapters
        let position = chapters.firstIndex { $0.index == chapter.index }

        return VStack(spacing: 0) {
            PaginatedReaderView(
                book: book,
                document: document,
                chapter: chapter,
                readingSize: readingSizeValue,
                readingLineHeight: readingLineHeight,
                readingFont: readingFont,
                translationEnabled: translationEnabled,
                displayMode: displayMode,
                translations: translations,
                tappedSentence: tappedSentence,
                activeSentence: spokenSentence,
                startAt: pageSentence,
                onChapterChange: { index in
                    guard index != chapter.index else { return }
                    chapterIndex = index
                    scrollToken += 1
                },
                onPreviousChapter: {
                    if let position, position > 0 {
                        jump(to: chapters[position - 1].index)
                    }
                },
                onNextChapter: {
                    if let position, position + 1 < chapters.count {
                        jump(to: chapters[position + 1].index)
                    }
                }
            )

            readerBar(chapter)
        }
    }

    private func chapterContent(_ chapter: BookDocument.Chapter) -> some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            // Autoscroll's 35 % reading line: a chapter jump lands its
                            // first sentence here instead of under the navigation bar.
                            Color.clear
                                .frame(height: max(0, geometry.size.height * 0.35 - FLXSpacing.lg))
                                .id(Self.chapterTopID)

                            if let translationError {
                                Text(translationError)
                                    .flxFont(.subheadline)
                                    .foregroundStyle(theme.colors.destructive)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(FLXSpacing.md)
                                    .background(
                                        theme.colors.card,
                                        in: RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous)
                                    )
                                    .padding(.horizontal, FLXSpacing.lg)
                                    .padding(.bottom, FLXSpacing.md)
                            }

                            LazyVStack(alignment: .leading, spacing: FLXReading.paragraphSpacing) {
                                ForEach(chapter.paragraphs.indices, id: \.self) { index in
                                    if translationEnabled {
                                        TranslatedParagraphView(
                                            paragraph: chapter.paragraphs[index],
                                            mode: displayMode,
                                            translations: translations,
                                            tappedSentence: tappedSentence,
                                            readingSize: readingSizeValue,
                                            readingLineHeight: readingLineHeight,
                                            readingFont: readingFont,
                                            activeSentence: spokenSentence ?? tappedSentence,
                                            onSeek: seek
                                        )
                                        .id(index)
                                    } else {
                                        ParagraphView(
                                            paragraph: chapter.paragraphs[index],
                                            readingSize: readingSizeValue,
                                            readingLineHeight: readingLineHeight,
                                            readingFont: readingFont,
                                            activeSentence: spokenSentence ?? tappedSentence,
                                            onSeek: seek
                                        )
                                        .id(index)
                                    }
                                }
                            }
                            .padding(.horizontal, FLXSpacing.lg)
                            .padding(.vertical, FLXSpacing.lg)
                            .frame(maxWidth: FLXReading.maxMeasure, alignment: .leading)
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .scrollIndicators(.hidden)
                    .simultaneousGesture(
                        DragGesture(minimumDistance: FLXSpacing.md).onChanged { _ in
                            highlight.userDidDrag()
                        }
                    )
                    .onChange(of: playing) { _, playing in
                        highlight.playbackChanged(playing)
                    }
                    .onChange(of: spokenSentence) { _, sentence in
                        highlight.sentenceChanged(sentence)
                        guard let sentence, highlight.followMode else { return }
                        if sentence.chapter != chapter.index {
                            chapterIndex = sentence.chapter
                            followNeedsReveal = true
                        }
                        followTarget = sentence
                    }
                    .task(id: chapter.paragraphs.count) {
                        await runBenchmarkIfNeeded(proxy, paragraphCount: chapter.paragraphs.count)
                    }
                    .task(id: "\(chapter.index)-\(scrollToken)") {
                        await scroll(proxy, chapter: chapter)
                    }
                    .task(id: layoutToken) {
                        guard let layoutAnchor, layoutAnchor.chapter == chapter.index else { return }
                        await restore(layoutAnchor, in: chapter, proxy: proxy)
                    }
                    .task(id: followTarget) {
                        guard let followTarget, followTarget.chapter == chapter.index else { return }
                        if followNeedsReveal {
                            followNeedsReveal = false
                            await reveal(followTarget, in: chapter, proxy: proxy, animated: !reduceMotion)
                        } else {
                            await Task.yield()
                            guard highlight.followMode else { return }
                            scroll(followTarget, proxy: proxy, animated: !reduceMotion)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        if highlight.showsFollowPill {
                            followPill(proxy, chapter: chapter)
                                .padding(.bottom, FLXSpacing.lg)
                                .transition(.opacity)
                        }
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: highlight.showsFollowPill)
                }
            }

            readerBar(chapter)
        }
    }

    /// The docked player bar owns the secondary chapter skip. Long-pressing the
    /// bar keeps the same actions reachable without aiming at a chevron.
    private func readerBar(_ chapter: BookDocument.Chapter) -> some View {
        let chapters = sortedChapters
        let position = chapters.firstIndex { $0.index == chapter.index }
        let previous = position.flatMap { $0 > 0 ? chapters[$0 - 1] : nil }
        let next = position.flatMap { $0 + 1 < chapters.count ? chapters[$0 + 1] : nil }

        return HStack(spacing: FLXSpacing.md) {
            chapterSkipButton(
                systemImage: "backward.end",
                label: "Previous chapter",
                enabled: previous != nil
            ) {
                if let previous { jump(to: previous.index) }
            }

            VStack(spacing: FLXSpacing.xs) {
                Text("Chapter \((position ?? 0) + 1) of \(chapters.count)")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
                Text(chapter.title ?? "Chapter \(chapter.index + 1)")
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.foreground)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)

            chapterSkipButton(
                systemImage: "forward.end",
                label: "Next chapter",
                enabled: next != nil
            ) {
                if let next { jump(to: next.index) }
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
        .padding(.vertical, FLXSpacing.sm)
        .background(theme.colors.card)
        .contextMenu {
            if let previous {
                Button("Previous chapter", systemImage: "backward.end") {
                    jump(to: previous.index)
                }
            }
            if let next {
                Button("Next chapter", systemImage: "forward.end") {
                    jump(to: next.index)
                }
            }
        }
    }

    private func chapterSkipButton(
        systemImage: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .flxFont(.body)
                .foregroundStyle(theme.colors.foreground)
                .frame(minWidth: 44, minHeight: 44)
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var sortedChapters: [BookDocument.Chapter] {
        document?.chapters.sorted { $0.index < $1.index } ?? []
    }

    private var spokenSentence: SentenceID? {
        #if DEBUG
        demoSentence ?? activeSentence
        #else
        activeSentence
        #endif
    }

    private var playing: Bool {
        #if DEBUG
        isPlaying || demoPlaying
        #else
        isPlaying
        #endif
    }

    /// Live offset inside the active sentence. Production playback supplies it
    /// through `audioOffset`; the debug drivers supply their own cursor.
    private var currentAudioOffset: TimeInterval {
        #if DEBUG
        demoSentence != nil ? demoOffset : audioOffset
        #else
        audioOffset
        #endif
    }

    private var readingSizeValue: CGFloat {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["BOOKREADER_READING_SIZE"],
           let value = Double(raw) {
            return clampSize(CGFloat(value))
        }
        #endif
        return readingSize
    }

    private var readingSize: CGFloat {
        clampSize(book.settings?.readingSize.map { CGFloat($0) } ?? CGFloat(defaultReadingSize))
    }

    private var readingLineHeight: CGFloat {
        let value = book.settings?.readingLineHeight ?? defaultReadingLineHeight
        return min(max(CGFloat(value), FLXReading.minLineHeight), FLXReading.maxLineHeight)
    }

    private var readingFont: FLXReadingFont {
        book.settings?.readingFont.flatMap(FLXReadingFont.init(rawValue:))
            ?? FLXReadingFont(rawValue: defaultReadingFont)
            ?? .serif
    }

    private func clampSize(_ size: CGFloat) -> CGFloat {
        min(max(size, FLXReading.minSize), FLXReading.maxSize)
    }

    private var loading: some View {
        VStack(spacing: FLXSpacing.sm) {
            ProgressView()
                .tint(theme.colors.tint)
            Text("Opening chapter…")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var failure: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Text("The extracted text for this book is unavailable.")
                .flxFont(.body)
                .foregroundStyle(theme.colors.foreground)
            Text("Re-import the book to read it.")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        .padding(FLXSpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var chapterTitle: String {
        guard let document, let chapter = activeChapter(in: document) else { return book.title }
        return chapter.title ?? "Chapter \(chapter.index + 1)"
    }

    /// The displayed chapter's current sentence: playback, a tap, or the
    /// opening position. A page is a projection of it, never a second cursor.
    private var pageSentence: SentenceID? {
        guard let document, let chapter = activeChapter(in: document) else { return nil }
        let candidates = [spokenSentence, tappedSentence, startAt]
        return candidates.compactMap { $0 }.first { $0.chapter == chapter.index }
            ?? chapter.paragraphs.first?.sentences.first?.id
    }

    private var pageLabel: String? {
        document?.pageLabel(for: pageSentence, language: book.sourceLanguage)
    }

    private func activeChapter(in document: BookDocument) -> BookDocument.Chapter? {
        if let chapterIndex,
           let match = document.chapters.first(where: { $0.index == chapterIndex }) {
            return match
        }
        return document.chapters.min { $0.index < $1.index }
    }

    private func seek(_ id: SentenceID) {
        tappedSentence = id
        onSeek(id)
        translateTapped(id)
    }

    /// The cursor reaching `nil` after this sentence means playback ran out;
    /// a pause leaves the sentence in place instead.
    private func isLastSentence(_ id: SentenceID) -> Bool {
        guard let document else { return false }
        let lastChapter = document.chapters.max { $0.index < $1.index }
        guard lastChapter?.index == id.chapter else { return false }
        return lastChapter?.paragraphs.last?.sentences.last?.id == id
    }

    private func followPill(_ proxy: ScrollViewProxy, chapter: BookDocument.Chapter) -> some View {
        Button {
            highlight.resumeFollowing()
            guard let target = spokenSentence else { return }
            if target.chapter == chapter.index {
                Task { await reveal(target, in: chapter, proxy: proxy, animated: !reduceMotion) }
            } else {
                chapterIndex = target.chapter
                followNeedsReveal = true
                followTarget = target
            }
        } label: {
            Label("Follow", systemImage: "arrow.down.to.line")
                .flxFont(.subheadline, weight: .medium)
                .foregroundStyle(theme.colors.foreground)
                .padding(.horizontal, FLXSpacing.md)
                .padding(.vertical, FLXSpacing.sm)
                .background(theme.colors.card, in: Capsule())
        }
        .accessibilityHint("Jumps to the sentence being read and follows it")
    }

    /// A far jump builds the target paragraph first; the sentence view only
    /// exists once its lazy paragraph has been realised.
    private func reveal(
        _ sentence: SentenceID,
        in chapter: BookDocument.Chapter,
        proxy: ScrollViewProxy,
        animated: Bool
    ) async {
        await Task.yield()
        guard highlight.followMode else { return }
        if let paragraph = chapter.paragraphs.firstIndex(where: { paragraph in
            paragraph.sentences.contains { $0.id == sentence }
        }) {
            proxy.scrollTo(paragraph, anchor: .top)
            try? await Task.sleep(for: .milliseconds(80))
            guard highlight.followMode, !Task.isCancelled else { return }
        }
        scroll(sentence, proxy: proxy, animated: animated)
    }

    private func scroll(_ sentence: SentenceID, proxy: ScrollViewProxy, animated: Bool) {
        let move = { proxy.scrollTo(sentence, anchor: UnitPoint(x: 0.5, y: 0.35)) }
        if animated {
            withAnimation(.easeOut(duration: 0.32)) { move() }
        } else {
            move()
        }
    }

    /// A typography change re-lays the whole chapter; put the sentence the
    /// reader was on back on the 35 % line instead of keeping a stale offset.
    private func restore(_ sentence: SentenceID, in chapter: BookDocument.Chapter, proxy: ScrollViewProxy) async {
        await Task.yield()
        if let index = chapter.paragraphs.firstIndex(where: { paragraph in
            paragraph.sentences.contains { $0.id == sentence }
        }) {
            proxy.scrollTo(index, anchor: .top)
            try? await Task.sleep(for: .milliseconds(80))
            guard !Task.isCancelled else { return }
        }
        scroll(sentence, proxy: proxy, animated: false)
    }

    /// Every chapter pick goes through here, including the current chapter so
    /// picking it returns the reader to the top.
    private func jump(to index: Int) {
        chapterIndex = index
        tappedSentence = nil
        scrollToken += 1
    }

    /// The lazy stack must realise the target paragraph before the sentence
    /// itself becomes a scroll target.
    private func scroll(_ proxy: ScrollViewProxy, chapter: BookDocument.Chapter) async {
        await Task.yield()

        guard !didScrollToInitial else {
            proxy.scrollTo(Self.chapterTopID, anchor: .top)
            return
        }
        didScrollToInitial = true

        if let startAt,
           startAt.chapter == chapter.index,
           let paragraphIndex = chapter.paragraphs.firstIndex(where: { paragraph in
               paragraph.sentences.contains { $0.id == startAt }
           }) {
            proxy.scrollTo(paragraphIndex, anchor: .top)
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            proxy.scrollTo(startAt, anchor: UnitPoint(x: 0.5, y: 0.35))
        } else {
            proxy.scrollTo(Self.chapterTopID, anchor: .top)
        }
    }

    #if DEBUG
    @State private var benchmarkStarted = false

    /// Physical-device frame check: open a 5 000-sentence chapter and scroll it.
    private func runBenchmarkIfNeeded(_ proxy: ScrollViewProxy, paragraphCount: Int) async {
        guard ProcessInfo.processInfo.environment["BOOKREADER_READER_BENCH"] != nil,
              !benchmarkStarted,
              paragraphCount > 1 else { return }
        benchmarkStarted = true

        try? await Task.sleep(for: .seconds(1))
        let meter = ScrollBenchmark(tag: "T025BENCH")
        meter.start()

        let step = max(1, paragraphCount / 40)
        let forward = Array(stride(from: 0, to: paragraphCount, by: step))
        let backward = Array(forward.reversed())
        for index in forward + backward {
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: 0.35)) {
                proxy.scrollTo(index, anchor: .top)
            }
            try? await Task.sleep(for: .milliseconds(380))
        }

        let summary = meter.finish()
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? summary.write(
                to: documents.appendingPathComponent("t025-bench.txt"),
                atomically: true,
                encoding: .utf8
            )
        }
        exit(0)
    }

    /// Screenshot hook for T044: set a real per-book translation mode through
    /// the same settings the sheet writes. `BOOKREADER_FAKE_TRANSLATION` makes
    /// the simulator render sentences without Apple's language pair.
    private func runTranslationDisplayDemo() {
        let environment = ProcessInfo.processInfo.environment
        let settings = book.settings ?? makeSettings()
        settings.translationEngine = "apple"
        settings.targetLanguage = book.sourceLanguage.hasPrefix("uk") ? "en" : "uk"
        settings.translationDisplayMode =
            environment["BOOKREADER_TRANSLATION_MODE"] ?? TranslationDisplayMode.interleaved.rawValue
        if let prompt = environment["BOOKREADER_TRANSLATION_PROMPT"] {
            settings.extraPrompt = prompt
        }
        try? modelContext.save()
        translationRevision += 1
        if environment["BOOKREADER_TRANSLATION_SETTINGS"] != nil {
            showingTranslationSettings = true
        }
    }

    /// Screenshot hook for T043: seed a translation under the old prompt, then
    /// save a new prompt so the reader shows the invalidation warning.
    private func runTranslationPromptWarningDemo() async {
        let settings = book.settings ?? makeSettings()
        settings.translationEngine = "qwen3-1.7b-iq4xs"
        settings.targetLanguage = "en"
        settings.extraPrompt = "Старий стиль"
        try? modelContext.save()

        let oldContext = TranslationContext(
            sourceLanguage: book.sourceLanguage,
            targetLanguage: "en",
            extraPrompt: settings.extraPrompt
        )
        let oldHash = TranslationPrompt.promptHash(
            engineID: LlamaTranslationEngine.engineID,
            context: oldContext
        )
        let key = TranslationCache.key(
            text: "demo sentence",
            engineID: LlamaTranslationEngine.engineID,
            targetLanguage: "en",
            promptHash: oldHash
        )
        await TranslationCache().put(
            key,
            text: "demo translation",
            bookID: book.id,
            chapter: chapterIndex ?? 0,
            promptHash: oldHash
        )
        saveTranslationPrompt("Новий стиль")
    }
    #else
    private func runBenchmarkIfNeeded(_ proxy: ScrollViewProxy, paragraphCount: Int) async {}
    #endif

    @MainActor
    private func load() async {
        if progressStore == nil {
            progressStore = ProgressStore(context: modelContext, book: book)
        }
        guard let textPath = book.textPath else {
            loadFailed = true
            return
        }

        let loaded = await Task.detached(priority: .userInitiated) { () -> BookDocument? in
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: textPath)) else { return nil }
            return try? JSONDecoder().decode(BookDocument.self, from: data)
        }.value

        guard !Task.isCancelled else { return }
        document = loaded
        loadFailed = loaded == nil

        if let loaded {
            let fallback = loaded.chapters.min { $0.index < $1.index }?.index
            let focus = activeSentence ?? startAt
            var target = focus.flatMap { id in
                loaded.chapters.first(where: { $0.index == id.chapter })?.index
            } ?? fallback

            #if DEBUG
            if let raw = ProcessInfo.processInfo.environment["BOOKREADER_OPEN_CHAPTER"],
               let index = Int(raw),
               loaded.chapters.contains(where: { $0.index == index }) {
                target = index
            }
            #endif

            chapterIndex = target
            scrollToken += 1
            highlight.sentenceChanged(spokenSentence)
            highlight.playbackChanged(playing)
            if let spoken = spokenSentence {
                followTarget = spoken
                followNeedsReveal = true
            }

            #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if environment["BOOKREADER_TRANSLATION_TAP"] != nil,
               let first = loaded.chapters.first?.paragraphs.first?.sentences.first {
                tappedSentence = first.id
                translateTapped(first.id)
            }
            if environment["BOOKREADER_FOLLOW_AUDIO"] != nil {
                runFollowAudio()
            } else if environment["BOOKREADER_TIMELINE_DEMO"] != nil {
                runTimelineDemo()
            }
            #endif
        }
    }

    #if DEBUG
    /// Speaks the chapter and feeds the boundary callbacks playback will
    /// provide, so read-along can be checked before T036 exists.
    private func runFollowAudio() {
        guard let document else { return }
        let sentences = document.chapters.sorted { $0.index < $1.index }
            .flatMap { chapter in chapter.paragraphs.flatMap(\.sentences) }
            .map { ($0.id, $0.text) }
        guard !sentences.isEmpty else { return }

        let limit = ProcessInfo.processInfo.environment["BOOKREADER_FOLLOW_AUDIO_SECONDS"]
            .flatMap(Double.init) ?? 300
        let harness = FollowAudioHarness(
            sentences: sentences,
            limit: limit,
            onSentence: { id in
                demoPlaying = true
                demoSentence = id
                demoOffset = 0
            },
            onFinish: { log in
                // Nil first: ReaderView treats "after the last sentence" as finished.
                demoSentence = nil
                demoPlaying = false
                demoOffset = 0
                if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                    try? log.write(
                        to: documents.appendingPathComponent("t027-audio-boundaries.txt"),
                        atomically: true,
                        encoding: .utf8
                    )
                }
            }
        )
        audioHarness = harness
        harness.start()
    }

    /// Drives T030's timeline from a wall clock so the reader gets a real
    /// in-sentence offset before the audio engine lands.
    private func runTimelineDemo() {
        guard let document else { return }
        let sentences = document.chapters.sorted { $0.index < $1.index }
            .flatMap { chapter in chapter.paragraphs.flatMap(\.sentences) }
            .map(\.id)
        guard !sentences.isEmpty else { return }

        let step = ProcessInfo.processInfo.environment["BOOKREADER_TIMELINE_SENTENCE_SECONDS"]
            .flatMap(Double.init) ?? 2
        let entries = sentences.map { PlaybackTimeline.Entry(sentence: $0, duration: step) }

        demoPlaying = true
        Task { @MainActor in
            var timeline = PlaybackTimeline(entries: entries)
            let startedAt = Date()
            while !Task.isCancelled {
                let time = Date().timeIntervalSince(startedAt)
                if let sentence = timeline.advance(to: time).last {
                    demoSentence = sentence
                    demoOffset = 0
                }
                guard let cursor = timeline.cursor(at: time) else {
                    demoSentence = nil
                    demoPlaying = false
                    return
                }
                demoOffset = cursor.offset
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }
    #endif
}

private enum ReaderTranslationError: LocalizedError {
    case engineOff
    case requiresIOS18
    case modelMissing(String)
    case manifestMissing
    case unsupportedEngine(String)
    case emptyTranslation

    var errorDescription: String? {
        switch self {
        case .engineOff:
            "Translation is off for this book."
        case .requiresIOS18:
            "Apple translation needs iOS 18 or later."
        case .modelMissing(let id):
            "The \(id) translation model is not installed."
        case .manifestMissing:
            "The translation model manifest is missing from the app."
        case .unsupportedEngine(let id):
            "The \(id) translation engine is not available."
        case .emptyTranslation:
            "The translation engine returned nothing for this sentence."
        }
    }
}

#if DEBUG
/// UI evidence hook for the simulator, where Apple's Ukrainian pair is not
/// available. It never runs in a release build.
private final class FakeReaderTranslationEngine: TranslationEngine {
    nonisolated static let engineID = "fake-reader"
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

#if DEBUG
/// Spoken boundaries from the system voice, standing in for the T033+ engine.
private final class FollowAudioHarness: NSObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let sentences: [(SentenceID, String)]
    private let limit: TimeInterval
    private let onSentence: (SentenceID) -> Void
    private let onFinish: (String) -> Void
    private let startedAt = Date()
    private var index = 0
    private var log = ""
    private var finished = false

    init(
        sentences: [(SentenceID, String)],
        limit: TimeInterval,
        onSentence: @escaping (SentenceID) -> Void,
        onFinish: @escaping (String) -> Void
    ) {
        self.sentences = sentences
        self.limit = limit
        self.onSentence = onSentence
        self.onFinish = onFinish
        super.init()
        synthesizer.delegate = self
    }

    func start() {
        speakCurrent()
    }

    private func speakCurrent() {
        guard !finished else { return }
        guard index < sentences.count, Date().timeIntervalSince(startedAt) < limit else {
            finish()
            return
        }

        let utterance = AVSpeechUtterance(string: sentences[index].1)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.voice = AVSpeechSynthesisVoice(language: "uk-UA")
            ?? AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        synthesizer.stopSpeaking(at: .immediate)
        onFinish(log)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        guard index < sentences.count else { return }
        let id = sentences[index].0
        log += String(
            format: "%.2f %d:%d\n",
            Date().timeIntervalSince(startedAt),
            id.chapter,
            id.index
        )
        onSentence(id)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        index += 1
        speakCurrent()
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        finish()
    }
}
#endif
