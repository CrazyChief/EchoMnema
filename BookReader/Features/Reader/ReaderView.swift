import SwiftUI

/// A chapter as read prose: every sentence is its own tappable, highlightable view.
struct ReaderView: View {
    @Environment(\.flxTheme) private var theme

    let book: Book
    /// Chapter to open; the sentence only picks the chapter here (T028 adds exact resume).
    let initialSentence: SentenceID?
    /// Spoken sentence supplied by playback in T027.
    let activeSentence: SentenceID?
    let onSeek: (SentenceID) -> Void

    @State private var document: BookDocument?
    @State private var loadFailed = false
    @State private var chapterIndex: Int?
    @State private var tappedSentence: SentenceID?
    @State private var didScrollToInitial = false

    init(
        book: Book,
        initialSentence: SentenceID? = nil,
        activeSentence: SentenceID? = nil,
        onSeek: @escaping (SentenceID) -> Void = { _ in }
    ) {
        self.book = book
        self.initialSentence = initialSentence
        self.activeSentence = activeSentence
        self.onSeek = onSeek
    }

    var body: some View {
        Group {
            if let document {
                if let chapter = activeChapter(in: document) {
                    chapterContent(chapter)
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
        .navigationTitle(chapterTitle)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: book.textPath) { await load() }
    }

    private func chapterContent(_ chapter: BookDocument.Chapter) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: FLXReading.paragraphSpacing) {
                    ForEach(chapter.paragraphs.indices, id: \.self) { index in
                        ParagraphView(
                            paragraph: chapter.paragraphs[index],
                            readingSize: readingSize,
                            activeSentence: activeSentence ?? tappedSentence,
                            onSeek: seek
                        )
                        .id(index)
                    }
                }
                .padding(.horizontal, FLXSpacing.lg)
                .padding(.vertical, FLXSpacing.lg)
                .frame(maxWidth: FLXReading.maxMeasure, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .task(id: chapter.paragraphs.count) {
                await runBenchmarkIfNeeded(proxy, paragraphCount: chapter.paragraphs.count)
            }
            .task(id: initialSentence) {
                await scrollToInitial(proxy, chapter: chapter)
            }
        }
    }

    private var readingSize: CGFloat {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["BOOKREADER_READING_SIZE"],
           let value = Double(raw) {
            return min(max(CGFloat(value), FLXReading.minSize), FLXReading.maxSize)
        }
        #endif
        return FLXReading.defaultSize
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
    }

    /// Opens at the persisted sentence: the lazy stack must realise its paragraph
    /// before the sentence itself becomes a scroll target.
    private func scrollToInitial(_ proxy: ScrollViewProxy, chapter: BookDocument.Chapter) async {
        guard !didScrollToInitial,
              let target = initialSentence,
              target.chapter == chapter.index,
              let paragraphIndex = chapter.paragraphs.firstIndex(where: { paragraph in
                  paragraph.sentences.contains { $0.id == target }
              })
        else { return }
        didScrollToInitial = true

        await Task.yield()
        proxy.scrollTo(paragraphIndex, anchor: .top)
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        proxy.scrollTo(target, anchor: .center)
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
    #else
    private func runBenchmarkIfNeeded(_ proxy: ScrollViewProxy, paragraphCount: Int) async {}
    #endif

    @MainActor
    private func load() async {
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
            chapterIndex = initialSentence.flatMap { id in
                loaded.chapters.first(where: { $0.index == id.chapter })?.index
            } ?? fallback
        }
    }
}
