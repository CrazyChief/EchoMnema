import SwiftData
import SwiftUI
import UIKit

/// The book's home: cover, identity, one primary action, stats, chapters and
/// settings. Reads persisted rows only; opening it never parses the source.
struct BookDetailView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @EnvironmentObject private var nowPlaying: NowPlayingController

    let book: Book

    @State private var cover: UIImage?
    @State private var coverFailed = false
    @State private var showingEditor = false
    @State private var confirmingStartOver = false
    @State private var reading = false
    @State private var readerStart: SentenceID?

    /// Detail artwork is never full-resolution; 1200 px covers a phone at 3×.
    private let coverPixels = 1200

    var body: some View {
        ScrollView {
            VStack(spacing: FLXSpacing.xl) {
                coverHeader
                badges
                actions
                stats
                chapterList
                bookSettings
            }
            .padding(.bottom, FLXSpacing.xxl)
        }
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: book.updatedAt) { await loadCover() }
        .onAppear { recordOpen() }
        .navigationDestination(isPresented: $reading) {
            ReaderView(
                book: book,
                startAt: readerStart,
                activeSentence: nowPlaying.snapshot.bookID == book.id ? nowPlaying.snapshot.cursor : nil,
                isPlaying: nowPlaying.snapshot.bookID == book.id && nowPlaying.snapshot.isPlaying,
                onSeek: { sentence in
                    if nowPlaying.snapshot.bookID == book.id {
                        nowPlaying.seek(to: sentence)
                    }
                }
            )
        }
        .flxSheet(isPresented: $showingEditor) {
            MetadataEditorView(book: book)
        }
        .confirmationDialog("Start over?", isPresented: $confirmingStartOver, titleVisibility: .visible) {
            Button("Start over", role: .destructive) { startOver() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Progress will restart at the first sentence of the book.")
        }
    }

    // MARK: Cover and identity

    private var coverHeader: some View {
        Color.clear
            .aspectRatio(3.0 / 4.0, contentMode: .fit)
            .overlay {
                ZStack(alignment: .bottomLeading) {
                    coverArtwork
                    scrim
                    identity
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.xl))
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.top, FLXSpacing.sm)
    }

    @ViewBuilder
    private var coverArtwork: some View {
        if let cover {
            Image(uiImage: cover)
                .resizable()
                .scaledToFill()
                .accessibilityHidden(true)
        } else if book.coverPath == nil || coverFailed {
            CoverPlaceholder(title: book.title)
                .accessibilityHidden(true)
        } else {
            // A real cover is decoding off the main thread; keep the surface flat.
            theme.colors.muted
        }
    }

    /// Fades the artwork into the canvas so the title sits on charcoal, not on ink.
    @ViewBuilder
    private var scrim: some View {
        if reduceTransparency {
            VStack {
                Spacer(minLength: 0)
                theme.colors.background.frame(height: 176)
            }
        } else {
            LinearGradient(
                colors: [.clear, theme.colors.background.opacity(0.85), theme.colors.background],
                startPoint: .center,
                endPoint: .bottom
            )
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text(book.title)
                .flxFont(.title2)
                .foregroundStyle(theme.colors.foreground)
                .lineLimit(3)
            Text(book.author ?? "Unknown author")
                .flxFont(.body)
                .foregroundStyle(theme.colors.mutedForeground)
                .lineLimit(2)
        }
        .padding(FLXSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Badges

    private var badges: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: FLXSpacing.sm) {
                if let category = book.categories.first {
                    FLXBadge(category.name, variant: .secondary)
                }
                ForEach(book.tags.sorted { $0.name < $1.name }) { tag in
                    FLXBadge(tag.name, variant: .secondary)
                }
                FLXBadge(languageName, variant: .secondary)
                FLXBadge(voiceLabel, variant: .secondary)
            }
            .padding(.horizontal, FLXSpacing.lg)
        }
        .defaultScrollAnchor(.leading)
    }

    // MARK: Action

    private var progressFraction: Double {
        ProgressStore.fraction(for: book)
    }

    /// A finished book has no "continue" position left, so it offers Listen again.
    private var canContinue: Bool {
        guard let progress = book.progress else { return false }
        return !progress.finished
    }

    private var actions: some View {
        VStack(spacing: FLXSpacing.md) {
            if canContinue {
                FLXButton("Continue from \(Int((progressFraction * 100).rounded()))%") { listen() }
                    .flxShadow(.glow)
                    .accessibilityHint("Resumes narration from the saved sentence")
                FLXButton("Start over", variant: .secondary) { confirmingStartOver = true }
                    .accessibilityHint("Clears saved progress and starts from the first sentence")
            } else {
                FLXButton("Listen") { listen() }
                    .flxShadow(.glow)
                    .accessibilityHint("Starts narration from this book")
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
    }

    // MARK: Stats

    private var stats: some View {
        FLXCard {
            VStack(alignment: .leading, spacing: FLXSpacing.md) {
                HStack(alignment: .top) {
                    stat(value: "\(book.chapters.count)", label: "Chapters")
                    Spacer(minLength: FLXSpacing.lg)
                    stat(value: book.wordCount.formatted(), label: "Words")
                    if book.pageCount > 0 {
                        Spacer(minLength: FLXSpacing.lg)
                        stat(value: book.pageCount.formatted(), label: "Pages")
                    }
                }
                Text("Estimated listening time · \(estimatedListening)")
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
    }

    private func stat(value: String, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text(value)
                .flxFont(.title3)
                .foregroundStyle(theme.colors.foreground)
            Text(label)
                .flxFont(.caption)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        // One element per stat so VoiceOver reads the pair, not two loose labels.
        .accessibilityElement(children: .combine)
    }

    /// 150 words per minute is the stated assumption behind the estimate.
    private var estimatedListening: String {
        let minutes = max(Int((Double(book.wordCount) / 150).rounded()), 1)
        return Duration.seconds(minutes * 60)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    // MARK: Chapters

    private var chapterList: some View {
        FLXCard {
            VStack(alignment: .leading, spacing: FLXSpacing.none) {
                FLXCardHeader {
                    FLXCardTitle("Chapters")
                }

                let rows = book.chapters.sorted { $0.index < $1.index }
                ForEach(rows.indices, id: \.self) { index in
                    if index > 0 { FLXItemSeparator() }
                    let chapter = rows[index]
                    FLXItem {
                        FLXItemContent {
                            FLXItemTitle(chapter.title ?? "Chapter \(chapter.index + 1)")
                            FLXItemDescription("\(chapter.sentenceIDs.count) sentences")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
    }

    // MARK: Settings

    private var bookSettings: some View {
        FLXCard {
            VStack(alignment: .leading, spacing: FLXSpacing.none) {
                FLXCardHeader {
                    FLXCardTitle("Book settings")
                }

                Button {
                    showingEditor = true
                } label: {
                    FLXItem {
                        FLXItemMedia(variant: .icon) {
                            Image(systemName: "slider.horizontal.3")
                        }
                        FLXItemContent {
                            FLXItemTitle("Edit metadata")
                            FLXItemDescription("Title, author, language, encoding and category")
                        }
                        Image(systemName: "chevron.right")
                            .flxFont(.footnote)
                            .foregroundStyle(theme.colors.mutedForeground)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
    }

    // MARK: Actions

    private func listen() {
        // Recency is recorded here so the library's recent sort has its input
        // from every entry point.
        recordOpen()
        let position = ReadingPosition(book: book)?.sentenceID
        readerStart = position
        nowPlaying.start(book: book, context: modelContext, at: position)
        reading = true
    }

    /// Opening the detail screen is itself a use; recent order must not follow
    /// playback alone.
    private func recordOpen() {
        book.lastOpenedAt = .now
        try? modelContext.save()
    }

    private func startOver() {
        ProgressStore(context: modelContext, book: book).reset()
        recordOpen()
        readerStart = nil
        nowPlaying.start(book: book, context: modelContext, at: nil, force: true)
        reading = true
    }

    @MainActor
    private func loadCover() async {
        guard let coverPath = book.coverPath else {
            cover = nil
            coverFailed = false
            return
        }

        cover = nil
        coverFailed = false
        let image = await ThumbnailCache.shared.thumbnail(
            for: book.id,
            coverPath: coverPath,
            updatedAt: book.updatedAt,
            maxPixelSize: coverPixels
        )
        guard !Task.isCancelled else { return }
        cover = image
        coverFailed = image == nil
    }

    // MARK: Labels

    private var languageName: String {
        book.sourceLanguage == "und"
            ? "Unknown language"
            : (Locale.current.localizedString(forLanguageCode: book.sourceLanguage) ?? "Unknown language")
    }

    private var voiceLabel: String {
        if let voice = book.settings?.voiceID, !voice.isEmpty { return "Custom voice" }
        return "System voice"
    }
}
