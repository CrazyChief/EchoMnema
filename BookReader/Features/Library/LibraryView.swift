import SwiftData
import SwiftUI

/// Library root. T017 replaces the simple rows with the adaptive cover grid.
struct LibraryView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]
    @Query(sort: \Category.order) private var categories: [Category]
    @State private var successToast: ImportToast?
    @State private var failureToast: ImportToast?
    @State private var pendingDelete: Book?
    @State private var menuBook: Book?
    @State private var route: LibraryRoute?
    @State private var editingBook: Book?
    @State private var filters = FilterState()
    /// Search fields are built from a library snapshot, not from `FilterState`:
    /// rebuilding them per keystroke would rehydrate every book's relationships.
    @State private var searchIndex = LibrarySearchIndex()
    @State private var showingFilters = false
    @State private var showingCategories = false
    @State private var moveTarget: MoveTarget?
    @State private var benchmarkStarted = false
    @AppStorage("library.sort") private var storedSort = LibrarySort.recent.rawValue

    var body: some View {
        libraryScreen(filteredBooks)
            .onAppear {
                reindex()
                restoreSort()
            }
            .onChange(of: filters.sort) { _, sort in
                storedSort = sort.rawValue
            }
            .onChange(of: books.map(\.updatedAt)) { _, _ in reindex() }
            .onChange(of: categories.map(\.name)) { _, _ in reindex() }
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
            // One shared dialog instead of a UIMenu per tile: registering 60 menus
            // made the search-result update miss a frame when a new tile surfaced.
            .confirmationDialog(
                menuBook?.title ?? "Book",
                isPresented: menuBinding,
                titleVisibility: .visible
            ) {
                BookMenuActions(
                    book: menuBook,
                    onOpen: { book in menuBook = nil; open(book) },
                    onEdit: { book in menuBook = nil; editingBook = book },
                    onMove: { book in menuBook = nil; moveTarget = MoveTarget(books: [book]) },
                    onDelete: { book in menuBook = nil; pendingDelete = book }
                )
                Button("Cancel", role: .cancel) { menuBook = nil }
            }
    }

    private func libraryScreen(_ visible: [Book]) -> some View {
        VStack(spacing: FLXSpacing.xl) {
            LibrarySearchField(query: $filters.query)
            Group {
                if books.isEmpty {
                    emptyState
                } else {
                    importedBooks(visible)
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
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { showingCategories = true } label: {
                    Image(systemName: "folder")
                }
                .accessibilityLabel("Manage categories")
            }
        }
        .navigationDestination(item: $route) { route in
            switch route {
            case .detail(let book):
                BookDetailView(book: book)
            case .resume(let book, let position):
                ResumeView(book: book, position: position)
            }
        }
        .flxSheet(isPresented: editingSheetPresented) {
            if let editingBook {
                MetadataEditorView(book: editingBook)
            }
        }
        .flxSheet(isPresented: $showingCategories) {
            CategoriesSheet()
        }
        .flxSheet(isPresented: $showingFilters) {
            FiltersSheet(filters: $filters, books: books)
        }
        .flxSheet(item: $moveTarget) { target in
            MoveBooksSheet(books: target.books)
        }
        .onChange(of: categories.map(\.persistentModelID)) { _, ids in
            // A deleted category must not leave the grid filtered by a dead object.
            if case .category(let category) = filters.category, !ids.contains(category.persistentModelID) {
                filters.category = .all
            }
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

    private func importedBooks(_ visible: [Book]) -> some View {
        VStack(spacing: FLXSpacing.md) {
            FilterBar(filters: $filters, onOpen: { showingFilters = true })

            if !categories.isEmpty, filters.category != .all, !visible.isEmpty {
                HStack {
                    FLXButton(
                        "Move \(CategoryStore.bookCount(visible.count)) to…",
                        variant: .secondary
                    ) {
                        moveTarget = MoveTarget(books: visible)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, FLXSpacing.lg)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    if let continueBook {
                        ContinueCard(
                            book: continueBook,
                            onContinue: { resume(continueBook) },
                            onOpen: { open(continueBook) }
                        )
                        .padding(.horizontal, FLXSpacing.lg)
                        .padding(.top, FLXSpacing.lg)
                    }

                    if visible.isEmpty {
                        FLXEmpty {
                            FLXEmptyHeader {
                                FLXEmptyMedia(variant: .icon) {
                                    Image(systemName: "line.3.horizontal.decrease")
                                }
                                FLXEmptyTitle("No books match these filters")
                                FLXEmptyDescription("Clear a filter or choose another category.")
                            }
                            FLXEmptyContent {
                                FLXButton("Clear filters", variant: .secondary) {
                                    filters.clear()
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(FLXSpacing.xxl)
                    } else {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 150), spacing: FLXSpacing.lg)],
                            spacing: FLXSpacing.lg
                        ) {
                            ForEach(visible) { book in
                                tile(book)
                            }
                        }
                        .padding(FLXSpacing.lg)
                    }
                }
                .task(id: books.count) { await runScrollBenchmarkIfNeeded(proxy) }
            }
        }
    }

    private var filteredBooks: [Book] {
        filters.apply(to: books, search: searchIndex)
    }

    /// Filters narrow the grid, not the resume offer; an active filter hides the
    /// card instead of pointing at a book the user just filtered out.
    private var continueBook: Book? {
        guard !filters.isActive else { return nil }
        return ContinueCard.latest(in: books)
    }

    private func restoreSort() {
        filters.sort = LibrarySort(rawValue: storedSort) ?? .recent
    }

    private func tile(_ book: Book) -> some View {
        BookTile(
            book: book,
            onOpen: { open(book) },
            onLongPress: { menuBook = book }
        )
        .equatable()
        .id(book.id)
    }

    private func reindex() {
        searchIndex = LibrarySearchIndex(books: books)
    }

    private var deleteConfirmation: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    private var menuBinding: Binding<Bool> {
        Binding(
            get: { menuBook != nil },
            set: { if !$0 { menuBook = nil } }
        )
    }

    private var editingSheetPresented: Binding<Bool> {
        Binding(
            get: { editingBook != nil },
            set: { if !$0 { editingBook = nil } }
        )
    }

    private func open(_ book: Book) {
        stampOpen(book)
        route = .detail(book)
    }

    /// Continue goes to the persisted sentence, not to the book's start.
    private func resume(_ book: Book) {
        guard let position = ReadingPosition(book: book) else {
            open(book)
            return
        }
        stampOpen(book)
        route = .resume(book, position)
    }

    private func stampOpen(_ book: Book) {
        // The detail screen records recency when an action starts; opening the
        // grid tile is itself an open, so it is stamped here too.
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

    /// Physical-device frame check: 60 seeded books, scroll to the end and back.
    private func runScrollBenchmarkIfNeeded(_ proxy: ScrollViewProxy) async {
        #if DEBUG
        guard ProcessInfo.processInfo.environment["BOOKREADER_SCROLL_BENCH"] != nil,
              !benchmarkStarted,
              books.count >= 60 else { return }
        benchmarkStarted = true

        try? await Task.sleep(for: .seconds(1))
        let meter = ScrollBenchmark()
        meter.start()

        let forward = Array(stride(from: 0, to: books.count, by: 4))
        let backward = Array(stride(from: books.count - 1, through: 0, by: -4))
        for index in forward + backward {
            guard !Task.isCancelled else { return }
            withAnimation(.linear(duration: 0.45)) {
                proxy.scrollTo(books[index].id, anchor: .top)
            }
            try? await Task.sleep(for: .milliseconds(500))
        }

        meter.finish()
        exit(0)
        #endif
    }
}

private enum LibraryRoute: Identifiable, Hashable {
    case detail(Book)
    case resume(Book, ReadingPosition)

    var id: String {
        switch self {
        case .detail(let book):
            "detail-\(book.id)"
        case .resume(let book, let position):
            "resume-\(book.id)-\(position.chapterIndex)-\(position.sentenceIndex)"
        }
    }
}

private struct MoveTarget: Identifiable {
    let id = UUID()
    let books: [Book]
}

/// The long-press actions, kept as plain buttons so no per-tile UIMenu is
/// registered. One dialog serves the whole grid.
private struct BookMenuActions: View {
    let book: Book?
    let onOpen: (Book) -> Void
    let onEdit: (Book) -> Void
    let onMove: (Book) -> Void
    let onDelete: (Book) -> Void

    var body: some View {
        if let book {
            Button("Open") { onOpen(book) }
            Button("Edit metadata") { onEdit(book) }
            Button("Move to category") { onMove(book) }
            Button("Delete", role: .destructive) { onDelete(book) }
        }
    }
}
