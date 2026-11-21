import SwiftUI

/// Continue-listening surface above the library grid. It only ever points at
/// an unfinished book, so a completed book never offers a dead resume.
struct ContinueCard: View {
    @Environment(\.flxTheme) private var theme

    let book: Book
    var onContinue: () -> Void = {}
    var onOpen: () -> Void = {}

    /// Most recently read unfinished book, or `nil` when there is nothing to resume.
    static func latest(in books: [Book]) -> Book? {
        books
            .filter { $0.progress.map { !$0.finished } ?? false }
            .max { lhs, rhs in
                let left = lhs.progress?.updatedAt ?? .distantPast
                let right = rhs.progress?.updatedAt ?? .distantPast
                if left != right { return left < right }
                return (lhs.lastOpenedAt ?? .distantPast) < (rhs.lastOpenedAt ?? .distantPast)
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text("Continue listening")
                .flxFont(.caption)
                .foregroundStyle(theme.colors.mutedForeground)
                .accessibilityAddTraits(.isHeader)

            Text(book.title)
                .flxFont(.headline)
                .foregroundStyle(theme.colors.foreground)
                .lineLimit(2)

            Text(book.author ?? "Unknown author")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
                .lineLimit(1)

            Text(positionLabel)
                .flxFont(.caption)
                .foregroundStyle(theme.colors.mutedForeground)

            HStack(spacing: FLXSpacing.sm) {
                FLXButton("Continue", systemImage: "play.fill", action: onContinue)
                FLXButton("Open book", variant: .secondary, action: onOpen)
            }
            .padding(.top, FLXSpacing.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Tonal card surface like a tile: no border, only the theme's card fill.
        .padding(FLXSpacing.lg)
        .background(theme.colors.card)
        .clipShape(RoundedRectangle(cornerRadius: theme.radius.lg))
    }

    /// "ch. 3 of 18 · 24%" straight from the persisted progress row.
    private var positionLabel: String {
        let percent = Int((BookTile.progressFraction(for: book) * 100).rounded())
        let total = book.chapters.count
        guard let progress = book.progress, total > 0 else { return "\(percent)%" }
        let chapter = min(max(progress.chapterIndex + 1, 1), total)
        return "ch. \(chapter) of \(total) · \(percent)%"
    }
}
