import SwiftUI
import UIKit

/// One library cell: 2:3 cover, two-line title, one-line author, progress ring
/// or "Done" badge, and the long-press actions from the Book tile contract.
struct BookTile: View, Equatable {
    @Environment(\.flxTheme) private var theme

    let book: Book
    var onOpen: () -> Void = {}
    var onLongPress: () -> Void = {}

    @State private var thumbnail: UIImage?
    @State private var coverFailed = false

    /// 600 px covers the widest iPhone grid cell at 3× without keeping a full cover.
    private let thumbnailPixels = 600

    private var thumbnailKey: ThumbnailKey {
        ThumbnailKey(bookID: book.id, updatedAt: book.updatedAt)
    }

    /// Only what the tile draws takes part; action closures change every render.
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.book.id == rhs.book.id
            && lhs.book.updatedAt == rhs.book.updatedAt
            && lhs.book.progress?.updatedAt == rhs.book.progress?.updatedAt
    }

    var body: some View {
        card
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onLongPressGesture(perform: onLongPress)
        .task(id: thumbnailKey) { await loadCover() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            cover

            Text(book.title)
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.cardForeground)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)

            Text(book.author ?? "Unknown author")
                .flxFont(.caption)
                .foregroundStyle(theme.colors.mutedForeground)
                .lineLimit(1)
        }
        // A tonal card surface, not FLXCard: the style indirection (AnyView) is
        // rebuilt for every cell on a grid update and its border breaks the
        // no-border rule. Same padding, radius and card fill as the component.
        .padding(FLXSpacing.lg)
        .background(theme.colors.card)
        .clipShape(RoundedRectangle(cornerRadius: theme.radius.lg))
    }

    // MARK: Cover

    private var cover: some View {
        ZStack(alignment: .bottomTrailing) {
            coverImage

            if let progress = book.progress {
                if progress.finished {
                    FLXBadge("Done", variant: .secondary)
                        .padding(FLXSpacing.sm)
                } else {
                    BookProgressRing(fraction: progressFraction)
                        .padding(FLXSpacing.sm)
                }
            }
        }
    }

    /// `Color.clear` owns the 2:3 layout; the artwork is an overlay so a full-size
    /// image can never stretch the grid cell.
    private var coverImage: some View {
        Color.clear
            .aspectRatio(2.0 / 3.0, contentMode: .fit)
            .overlay { coverArtwork }
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.md))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var coverArtwork: some View {
        if let thumbnail {
            Image(uiImage: thumbnail)
                .resizable()
                .scaledToFill()
        } else if book.coverPath == nil || coverFailed {
            CoverPlaceholder(title: book.title, reservesBadgeSpace: book.progress != nil)
        } else {
            // A real cover is being decoded off the main thread; keep the surface flat.
            theme.colors.muted
        }
    }

    @MainActor
    private func loadCover() async {
        guard let coverPath = book.coverPath else {
            thumbnail = nil
            coverFailed = false
            return
        }

        thumbnail = nil
        coverFailed = false
        let image = await ThumbnailCache.shared.thumbnail(
            for: book.id,
            coverPath: coverPath,
            updatedAt: book.updatedAt,
            maxPixelSize: thumbnailPixels
        )
        guard !Task.isCancelled else { return }
        thumbnail = image
        coverFailed = image == nil
    }

    // MARK: Progress

    private var progressFraction: Double {
        Self.progressFraction(for: book)
    }

    static func progressFraction(for book: Book) -> Double {
        guard let progress = book.progress else { return 0 }
        if progress.finished { return 1 }

        let chapters = book.chapters.sorted { $0.index < $1.index }
        let totalSentences = chapters.reduce(0) { $0 + $1.sentenceIDs.count }
        guard totalSentences > 0, progress.chapterIndex >= 0 else { return 0 }

        let completed = chapters.prefix(progress.chapterIndex).reduce(0) { $0 + $1.sentenceIDs.count }
        let current = chapters.indices.contains(progress.chapterIndex)
            ? chapters[progress.chapterIndex].sentenceIDs.count
            : 0
        let currentIndex = min(max(progress.sentenceIndex, 0), current)
        return min(max(Double(completed + currentIndex) / Double(totalSentences), 0), 1)
    }

    // MARK: Accessibility

    private var accessibilityLabel: String {
        "\(book.title), \(book.author ?? "Unknown author")"
    }

    private var accessibilityValue: String {
        guard let progress = book.progress else { return "Not started" }
        if progress.finished { return "Finished" }
        return "\(Int((progressFraction * 100).rounded())) percent listened"
    }
}

private struct ThumbnailKey: Equatable {
    let bookID: UUID
    let updatedAt: Date
}

private struct BookProgressRing: View {
    @Environment(\.flxTheme) private var theme

    let fraction: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(theme.colors.muted, lineWidth: 3)
            Circle()
                .trim(from: 0, to: max(0.02, min(fraction, 1)))
                .stroke(
                    theme.colors.primary,
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            Text("\(Int((fraction * 100).rounded()))%")
                .flxFont(.caption2)
                .foregroundStyle(theme.colors.foreground)
        }
        .frame(width: 38, height: 38)
        .padding(FLXSpacing.xs)
        .background(theme.colors.background.opacity(0.8), in: Circle())
    }
}
