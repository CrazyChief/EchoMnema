import SwiftData
import SwiftUI
import UIKit

/// Library root. T017 replaces the simple rows with the adaptive cover grid.
struct LibraryView: View {
    @Environment(\.flxTheme) private var theme
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]
    @State private var successToast: ImportToast?
    @State private var failureToast: ImportToast?

    var body: some View {
        VStack(spacing: FLXSpacing.xl) {
            Group {
                if books.isEmpty {
                    emptyState
                } else {
                    importedBooks
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Kept outside the branch: when the first book lands, swapping the
            // empty state must not tear down the in-flight batch.
            ImportButton(
                variant: books.isEmpty ? .primary : .secondary,
                successToast: $successToast,
                failureToast: $failureToast
            )
            .padding(.bottom, FLXSpacing.xl)
        }
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Library")
        .flxToast(
            item: $successToast,
            systemImage: "checkmark.circle.fill",
            duration: .seconds(6),
            title: { $0.title },
            message: { "\($0.message)" }
        )
        .flxToast(
            item: $failureToast,
            systemImage: "exclamationmark.triangle.fill",
            duration: .seconds(10),
            title: { $0.title },
            message: { "\($0.message)" }
        )
        // The toast icon takes the environment tint: emerald for success, destructive
        // while a failure is on screen. Everything else uses explicit theme tokens.
        .tint(failureToast == nil ? theme.colors.tint : theme.colors.destructive)
    }

    private var emptyState: some View {
        FLXEmpty {
            FLXEmptyHeader {
                FLXEmptyMedia(variant: .icon) {
                    Image(systemName: "books.vertical")
                }
                FLXEmptyTitle("No books yet")
                FLXEmptyDescription("Import EPUB, TXT, PDF, or FB2 files to begin listening.")
            }
        }
        .padding(FLXSpacing.xl)
    }

    private var importedBooks: some View {
        ScrollView {
            LazyVStack(spacing: FLXSpacing.md) {
                ForEach(books) { book in
                    FLXCard {
                        HStack(spacing: FLXSpacing.md) {
                            cover(for: book)
                            VStack(alignment: .leading, spacing: FLXSpacing.xs) {
                                FLXCardTitle(book.title)
                                FLXCardDescription(book.author ?? book.format.uppercased())
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .padding(FLXSpacing.xl)
        }
    }

    @ViewBuilder
    private func cover(for book: Book) -> some View {
        if let path = book.coverPath, let image = UIImage(contentsOfFile: path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 44, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
                .accessibilityHidden(true)
        } else {
            RoundedRectangle(cornerRadius: theme.radius.sm)
                .fill(theme.colors.muted)
                .frame(width: 44, height: 64)
                .overlay {
                    Image(systemName: "book.closed")
                        .foregroundStyle(theme.colors.mutedForeground)
                }
                .accessibilityHidden(true)
        }
    }
}
