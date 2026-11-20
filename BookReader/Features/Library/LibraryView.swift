import SwiftData
import SwiftUI

/// Library root. T017 replaces the simple rows with the adaptive cover grid.
struct LibraryView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]
    @State private var successToast: ImportToast?
    @State private var failureToast: ImportToast?
    @State private var pendingDelete: Book?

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
        .confirmationDialog(
            "Delete \(pendingDelete?.title ?? "book")?",
            isPresented: deleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete book", role: .destructive) {
                if let book = pendingDelete { delete(book) }
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("Its source, extracted text, cover and caches will be removed. This cannot be undone.")
        }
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
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150), spacing: FLXSpacing.lg)],
                spacing: FLXSpacing.lg
            ) {
                ForEach(books) { book in
                    BookTile(
                        book: book,
                        onOpen: { open(book) },
                        onEditMetadata: {},
                        onMoveToCategory: {},
                        onDelete: { pendingDelete = book }
                    )
                }
            }
            .padding(FLXSpacing.lg)
        }
    }

    private var deleteConfirmation: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    private func open(_ book: Book) {
        // T025 opens the reader; recency is recorded now so the T023 sort has its input.
        book.lastOpenedAt = .now
        try? modelContext.save()
    }

    private func delete(_ book: Book) {
        book.delete(from: modelContext)
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
        }
        pendingDelete = nil
    }
}
