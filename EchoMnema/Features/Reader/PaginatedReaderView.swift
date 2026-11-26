import SwiftUI

/// A chapter as whole screens of text. Every page comes from `PageLayoutEngine`;
/// the page is a projection of the sentence cursor, never a second cursor.
struct PaginatedReaderView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let book: Book
    let document: BookDocument
    let chapter: BookDocument.Chapter
    let readingSize: CGFloat
    let readingLineHeight: CGFloat
    let readingFont: FLXReadingFont
    let translationEnabled: Bool
    let displayMode: TranslationDisplayMode
    let translations: [SentenceID: String]
    let tappedSentence: SentenceID?
    let activeSentence: SentenceID?
    let startAt: SentenceID?
    let onChapterChange: (Int) -> Void
    let onPreviousChapter: () -> Void
    let onNextChapter: () -> Void

    @State private var layout: PageLayoutEngine.Layout?
    @State private var page = 0
    @State private var anchor: SentenceID?
    @State private var direction = 1
    @State private var chromeVisible = true

    private var motionReduced: Bool {
        if reduceMotion { return true }
        #if DEBUG
        return ProcessInfo.processInfo.environment["BOOKREADER_REDUCE_MOTION"] != nil
        #endif
        return false
    }
    #if DEBUG
    @State private var benchmarkStarted = false
    #endif

    private static let footerHeight: CGFloat = 36

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geometry in
                let size = pageSize(in: geometry.size)
                ZStack {
                    if let layout, layout.pages.indices.contains(page) {
                        pageView(layout.pages[page])
                            .id(page)
                            .transition(turnTransition)
                    } else {
                        ProgressView()
                            .tint(theme.colors.tint)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .overlay { tapZones }
                .simultaneousGesture(swipe)
                .task(id: request(for: size)) {
                    await load(size: size)
                }
            }

            footer
        }
        .onChange(of: activeSentence) { _, sentence in
            guard let sentence else { return }
            guard sentence.chapter == chapter.index else {
                onChapterChange(sentence.chapter)
                return
            }
            guard let layout, let target = layout.page(for: sentence), target != page else { return }
            turn(to: target)
        }
        .onChange(of: chapter.index) { _, _ in
            anchor = nil
            layout = nil
            page = 0
        }
        #if DEBUG
        .onChange(of: layout) { _, _ in
            Task { await runPageTurnBenchmarkIfNeeded() }
        }
        #endif
    }

    #if DEBUG
    /// 30 page turns with the same CADisplayLink meter used by the scroll benchmarks.
    private func runPageTurnBenchmarkIfNeeded() async {
        guard ProcessInfo.processInfo.environment["BOOKREADER_PAGE_TURN_BENCH"] != nil,
              !benchmarkStarted,
              let layout,
              layout.pageCount > 1 else { return }
        benchmarkStarted = true
        try? await Task.sleep(for: .seconds(1))
        let meter = ScrollBenchmark(tag: "T065TURNBENCH")
        meter.start()
        for _ in 0..<30 {
            guard !Task.isCancelled else { break }
            turn(to: (page + 1) % layout.pageCount)
            try? await Task.sleep(for: .milliseconds(250))
        }
        meter.finish()
    }
    #endif

    // MARK: Page

    private func pageView(_ page: PageLayoutEngine.Page) -> some View {
        VStack(alignment: .leading, spacing: FLXReading.paragraphSpacing) {
            ForEach(Array(page.fragments.enumerated()), id: \.offset) { _, fragment in
                Text(attributed(fragment))
                    .flxReading(
                        size: readingSize,
                        family: readingFont,
                        lineHeight: readingLineHeight
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.horizontal, FLXSpacing.lg)
        .padding(.vertical, FLXSpacing.lg)
        .frame(maxWidth: FLXReading.maxMeasure)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(page.text)
    }

    private func attributed(_ fragment: PageLayoutEngine.Fragment) -> AttributedString {
        var result = AttributedString()
        for run in fragment.runs {
            var piece = AttributedString(run.text)
            piece.foregroundColor = run.muted
                ? theme.colors.mutedForeground
                : theme.colors.foreground
            if run.sentence == activeSentence {
                piece.backgroundColor = theme.colors.primary.opacity(0.12)
            }
            result += piece
        }
        return result
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: FLXSpacing.md) {
            if let printedPage {
                Text(printedLabel(printedPage))
                    .flxFont(.caption2)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .accessibilityLabel(printedAccessibilityLabel(printedPage))
            }

            Spacer(minLength: 0)

            if let layout {
                Text("\(page + 1) / \(layout.pageCount)")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.foreground)
                    .monospacedDigit()
                    .accessibilityLabel(pageAnnouncement(page + 1, of: layout.pageCount))
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
        .frame(height: Self.footerHeight)
        .opacity(chromeVisible ? 1 : 0)
        .accessibilityHidden(!chromeVisible)
    }

    /// The printed page is a different fact from `n / M`; it is never merged
    /// into the screen page or used in its place.
    private var printedPage: Int? {
        guard let first = layout?.pages[safe: page]?.firstSentence else { return nil }
        return document.page(for: first)
    }

    private var ukrainian: Bool {
        book.sourceLanguage.hasPrefix("uk")
            || (book.sourceLanguage == "und" && document.opensInUkrainian)
    }

    private func printedLabel(_ page: Int) -> String {
        PageLabels.printed(page: page, ukrainian: ukrainian)
    }

    private func printedAccessibilityLabel(_ page: Int) -> String {
        PageLabels.printedAccessibility(page: page, ukrainian: ukrainian)
    }

    private func pageAnnouncement(_ page: Int, of count: Int) -> String {
        PageLabels.screen(page: page, of: count, ukrainian: ukrainian)
    }

    // MARK: Navigation

    private var tapZones: some View {
        HStack(spacing: 0) {
            tapZone(label: "Previous page") { previous() }
            tapZone(label: "Toggle controls") {
                withAnimation(motionReduced ? nil : .easeOut(duration: 0.16)) {
                    chromeVisible.toggle()
                }
            }
            tapZone(label: "Next page") { next() }
        }
    }

    private func tapZone(label: String, action: @escaping () -> Void) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { action() }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height),
                      abs(value.translation.width) > 48 else { return }
                value.translation.width < 0 ? next() : previous()
            }
    }

    private func previous() {
        if page > 0 {
            turn(to: page - 1)
        } else {
            onPreviousChapter()
        }
    }

    private func next() {
        guard let layout else { return }
        if page + 1 < layout.pageCount {
            turn(to: page + 1)
        } else {
            onNextChapter()
        }
    }

    private func turn(to target: Int) {
        guard let layout, layout.pages.indices.contains(target), target != page else { return }
        direction = target > page ? 1 : -1
        withAnimation(motionReduced ? nil : .easeOut(duration: 0.22)) {
            page = target
        }
        anchor = layout.pages[target].firstSentence
        #if DEBUG
        print(
            "T065 turn page=\(target + 1)/\(layout.pageCount) "
                + "sentence=\(anchor.map { "\($0.chapter):\($0.index)" } ?? "none") "
                + "motion=\(motionReduced ? "reduced" : "animated")"
        )
        #endif
    }

    private var turnTransition: AnyTransition {
        guard !motionReduced else { return .identity }
        return .asymmetric(
            insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: direction > 0 ? .leading : .trailing).combined(with: .opacity)
        )
    }

    // MARK: Layout

    private struct Request: Hashable {
        let chapter: Int
        let width: Int
        let height: Int
        let size: CGFloat
        let lineHeight: CGFloat
        let font: String
        let displayMode: String
        let translationCount: Int
        let tapped: SentenceID?
    }

    private func pageSize(in geometry: CGSize) -> CGSize {
        CGSize(
            width: max(0, min(geometry.width - FLXSpacing.lg * 2, FLXReading.maxMeasure)),
            height: max(0, geometry.height - FLXSpacing.lg * 2)
        )
    }

    private func request(for size: CGSize) -> Request {
        Request(
            chapter: chapter.index,
            width: Int((size.width * 100).rounded()),
            height: Int((size.height * 100).rounded()),
            size: readingSize,
            lineHeight: readingLineHeight,
            font: readingFont.rawValue,
            displayMode: displayMode.rawValue,
            translationCount: translations.count,
            tapped: tappedSentence
        )
    }

    private func load(size: CGSize) async {
        guard size.width > 1, size.height > 1 else { return }
        let blocks = buildBlocks()
        let typography = PageLayoutEngine.Typography(
            size: readingSize,
            lineHeight: readingLineHeight,
            font: readingFont
        )
        let bookID = book.id
        let chapterIndex = chapter.index

        let computed = await Task.detached(priority: .userInitiated) {
            PageLayoutEngine.layout(
                bookID: bookID,
                chapterIndex: chapterIndex,
                blocks: blocks,
                size: size,
                typography: typography
            )
        }.value

        guard !Task.isCancelled else { return }
        layout = computed
        page = targetPage(in: computed)
        anchor = computed.pages[safe: page]?.firstSentence
        #if DEBUG
        print("T065 layout chapter=\(chapterIndex) pages=\(computed.pageCount) size=\(Int(size.width))x\(Int(size.height))")
        #endif
    }

    private func targetPage(in layout: PageLayoutEngine.Layout) -> Int {
        guard layout.pageCount > 0 else { return 0 }
        for candidate in [anchor, activeSentence, startAt] {
            guard let candidate, candidate.chapter == chapter.index,
                  let target = layout.page(for: candidate) else { continue }
            return target
        }
        return min(page, layout.pageCount - 1)
    }

    private func buildBlocks() -> [PageLayoutEngine.Block] {
        guard translationEnabled else { return plainBlocks() }

        switch displayMode {
        case .translated:
            return chapter.paragraphs.map { paragraph in
                PageLayoutEngine.Block(segments: paragraph.sentences.map { sentence in
                    PageLayoutEngine.Segment(
                        text: translations[sentence.id] ?? "Translating…",
                        sentence: sentence.id,
                        muted: translations[sentence.id] == nil,
                        translated: true
                    )
                })
            }
        case .interleaved:
            return chapter.paragraphs.flatMap { paragraph in
                [
                    PageLayoutEngine.Block(segments: paragraph.sentences.map {
                        PageLayoutEngine.Segment(text: $0.text, sentence: $0.id, muted: true)
                    }),
                    PageLayoutEngine.Block(segments: paragraph.sentences.map { sentence in
                        PageLayoutEngine.Segment(
                            text: translations[sentence.id] ?? "Translating…",
                            sentence: sentence.id,
                            muted: translations[sentence.id] == nil,
                            translated: true
                        )
                    }),
                ]
            }
        case .original:
            return chapter.paragraphs.flatMap { paragraph -> [PageLayoutEngine.Block] in
                var result = [
                    PageLayoutEngine.Block(segments: paragraph.sentences.map {
                        PageLayoutEngine.Segment(text: $0.text, sentence: $0.id)
                    }),
                ]
                if let tappedSentence,
                   paragraph.sentences.contains(where: { $0.id == tappedSentence }),
                   let text = translations[tappedSentence] {
                    result.append(
                        PageLayoutEngine.Block(segments: [
                            PageLayoutEngine.Segment(
                                text: text,
                                sentence: tappedSentence,
                                translated: true
                            )
                        ])
                    )
                }
                return result
            }
        }
    }

    private func plainBlocks() -> [PageLayoutEngine.Block] {
        chapter.paragraphs.map { paragraph in
            PageLayoutEngine.Block(segments: paragraph.sentences.map {
                PageLayoutEngine.Segment(text: $0.text, sentence: $0.id)
            })
        }
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
