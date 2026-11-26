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
    @State private var reportToast: ImportToast?
    @State private var reportDetails: ImportToast?
    @State private var activeImports: [UUID: ImportUpdate] = [:]
    @State private var importService: ImportService?
    @State private var showingPicker = false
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
    /// The grid's first visible book; kept across navigation because opening a
    /// book reorders "recent" and would otherwise shift the viewport.
    @State private var gridTopBookID: UUID?
    @State private var returnAnchorID: UUID?
    #if DEBUG
    @State private var debugReaderOpened = false
    #endif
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
            .sheet(isPresented: $showingPicker) {
                DocumentPicker(contentTypes: ImportButton.contentTypes) { urls in
                    showingPicker = false
                    importFiles(urls)
                }
                .ignoresSafeArea()
            }
            .task { runDebugImportHookIfNeeded() }
            #if DEBUG
            .task(id: books.count) { openReaderIfRequested() }
            #endif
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
        LibrarySearchField(query: $filters.query) {
            VStack(spacing: FLXSpacing.lg) {
                libraryHeader

                Group {
                    if books.isEmpty && activeImports.isEmpty {
                        LibraryEmptyView { showingPicker = true }
                    } else {
                        importedBooks(visible)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.colors.background.ignoresSafeArea())
        // The content owns the large title so the FAB can sit in its row; the
        // navigation bar keeps only search and the category action.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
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
        // A partial batch stays until the reader opens the detail list.
        .flxToast(
            item: $reportToast,
            systemImage: "exclamationmark.triangle.fill",
            title: { $0.title },
            message: { "\($0.message)" }
        ) { toast in
            Button("Details") { reportDetails = toast }
        }
        .flxSheet(item: $reportDetails) { toast in
            ImportDetailsSheet(toast: toast)
        }
        // The toast icon takes the environment tint: emerald for success, destructive
        // while a failure is on screen. Everything else uses explicit theme tokens.
        .tint(failureToast != nil || reportToast != nil ? theme.colors.destructive : theme.colors.tint)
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
                ReaderView(book: book, startAt: position.sentenceID)
            case .read(let book):
                ReaderView(book: book)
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
        .onChange(of: route) { _, newValue in
            // Returning from detail: opening the book reordered "recent", so
            // pin the book that was at the top before it moved.
            guard newValue == nil, let anchor = returnAnchorID else { return }
            returnAnchorID = nil
            gridTopBookID = anchor
        }
    }

    private var libraryHeader: some View {
        HStack(alignment: .center, spacing: FLXSpacing.md) {
            Text("Library")
                .flxFont(.largeTitle, weight: .bold)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 0)

            // The screen's one emerald fill, floating in the title row.
            ImportButton { showingPicker = true }
        }
        .padding(.horizontal, FLXSpacing.lg)
    }

    private func importedBooks(_ visible: [Book]) -> some View {
        VStack(spacing: FLXSpacing.md) {
            if !books.isEmpty {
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

                    if visible.isEmpty && activeImports.isEmpty {
                        LibraryFilteredEmptyView { filters.clear() }
                            .frame(maxWidth: .infinity)
                    } else {
                        if !visible.isEmpty {
                            bookGrid(visible)
                        }

                        // In-flight files sit below the real grid and take the same
                        // cell shape, so the layout never jumps when covers land.
                        if !activeImports.isEmpty {
                            importGrid(visibleIsEmpty: visible.isEmpty)
                        }
                    }
                }
                .scrollPosition(id: $gridTopBookID, anchor: .top)
                .task(id: books.count) { await runScrollBenchmarkIfNeeded(proxy) }
            }
        }
    }

    private func bookGrid(_ visible: [Book]) -> some View {
        LazyVGrid(columns: gridColumns, spacing: FLXSpacing.lg) {
            ForEach(visible) { book in
                tile(book)
            }
        }
        .scrollTargetLayout()
        .padding(FLXSpacing.lg)
    }

    private func importGrid(visibleIsEmpty: Bool) -> some View {
        LazyVGrid(columns: gridColumns, spacing: FLXSpacing.lg) {
            ForEach(activeImports.values.sorted { $0.fileName < $1.fileName }) { update in
                LibrarySkeletonTile(fileName: update.fileName)
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
        .padding(.top, visibleIsEmpty ? FLXSpacing.lg : FLXSpacing.sm)
        .padding(.bottom, FLXSpacing.lg)
    }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 150), spacing: FLXSpacing.lg)]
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
        returnAnchorID = gridTopBookID
        stampOpen(book)
        route = .detail(book)
    }

    /// Continue goes to the persisted sentence, not to the book's start.
    private func resume(_ book: Book) {
        guard let position = ReadingPosition(book: book) else {
            open(book)
            return
        }
        returnAnchorID = gridTopBookID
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

    // MARK: - Import

    private func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let service = sharedImportService
        Task { @MainActor in
            var added: [ImportUpdate] = []
            var duplicates: [ImportUpdate] = []
            var failures: [ImportUpdate] = []

            for await update in service.importBooks(from: urls) {
                switch update.phase {
                case .copying, .parsing:
                    activeImports[update.id] = update
                case .finished:
                    activeImports[update.id] = nil
                    if update.isDuplicate { duplicates.append(update) } else { added.append(update) }
                case .failed:
                    activeImports[update.id] = nil
                    failures.append(update)
                }
            }

            present(added: added, duplicates: duplicates, failures: failures)
        }
    }

    private var sharedImportService: ImportService {
        if let importService { return importService }
        let created = ImportService(container: modelContext.container)
        importService = created
        return created
    }

    private func present(added: [ImportUpdate], duplicates: [ImportUpdate], failures: [ImportUpdate]) {
        if failures.isEmpty {
            let title: String
            var details: [String]
            if added.isEmpty, duplicates.count == 1, let duplicate = duplicates.first {
                title = "Already in library"
                details = ["\(duplicate.fileName) is already in your library."]
            } else {
                title = "Import complete"
                var parts: [String] = []
                if !added.isEmpty { parts.append(addedText(added.count)) }
                if !duplicates.isEmpty { parts.append("\(duplicates.count) already in the library.") }
                details = [parts.joined(separator: " ")]
                // The import report states the pages a PDF produced.
                details.append(contentsOf: added.compactMap { update in
                    guard update.pageCount > 0 else { return nil }
                    return "\(update.title ?? update.fileName): \(update.pageCount) pages"
                })
                // And the chapter headings the PDF supplied, so a fallback is visible.
                details.append(contentsOf: added.compactMap { update in
                    guard update.pageCount > 0 else { return nil }
                    let count = update.chapterCount
                    let result = count > 0
                        ? "\(count) \(count == 1 ? "chapter" : "chapters") detected"
                        : "no chapters found"
                    return "\(update.title ?? update.fileName): \(result)"
                })
                // And what the running-head pass removed, so a wrong rule is visible at once.
                details.append(contentsOf: added.compactMap { update in
                    guard update.removedLineCount > 0 else { return nil }
                    let sample = update.removedLineExamples.joined(separator: " · ")
                    let suffix = sample.isEmpty ? "" : " (e.g. \(sample))"
                    return "\(update.title ?? update.fileName): \(update.removedLineCount) running heads/page numbers removed\(suffix)"
                })
            }
            successToast = ImportToast(title: title, message: details.joined(separator: "\n"))
            return
        }

        let total = added.count + duplicates.count + failures.count
        if total == 1, let failure = failures.first {
            failureToast = ImportToast(
                title: "Could not import \(failure.fileName)",
                message: failure.message ?? "The file could not be read."
            )
            return
        }

        var details = failures.map { "\($0.fileName): \($0.message ?? "The file could not be read.")" }
        details.append(contentsOf: duplicates.map { "\($0.fileName): Already in your library." })
        reportToast = ImportToast(
            title: "Imported \(added.count) of \(total)",
            message: attentionText(failures: failures.count, duplicates: duplicates.count),
            details: details
        )
    }

    private func attentionText(failures: Int, duplicates: Int) -> String {
        var parts: [String] = []
        if failures > 0 {
            parts.append(failures == 1 ? "One file needs attention." : "\(failures) files need attention.")
        }
        if duplicates > 0 {
            parts.append(duplicates == 1 ? "One is already in your library." : "\(duplicates) are already in your library.")
        }
        return parts.joined(separator: " ")
    }

    private func addedText(_ count: Int) -> String {
        count == 1 ? "One book added." : "\(count) books added."
    }

    #if DEBUG
    /// Lets a UI run drive the same path as the picker without tapping Files.
    private func runDebugImportHookIfNeeded() {
        if let query = ProcessInfo.processInfo.environment["BOOKREADER_LIBRARY_QUERY"] {
            filters.query = query
        }
        if ProcessInfo.processInfo.environment["BOOKREADER_SHOW_PICKER"] != nil {
            showingPicker = true
            return
        }
        guard let value = ProcessInfo.processInfo.environment["BOOKREADER_IMPORT_FILES"] else { return }
        // Relative entries resolve inside the app's Documents, which lets a
        // physical-device run seed files without knowing the container UUID.
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        importFiles(
            value.split(separator: ":").map { entry in
                let path = String(entry)
                return path.hasPrefix("/") ? URL(fileURLWithPath: path) : documents.appendingPathComponent(path)
            }
        )
    }

    /// Lets a physical-device run open the first book straight from a seeded library.
    private func openReaderIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        guard environment["BOOKREADER_OPEN_READER"] != nil || environment["BOOKREADER_OPEN_DETAIL"] != nil,
              !debugReaderOpened else { return }
        let requested = environment["BOOKREADER_OPEN_BOOK"].map { query in
            books.first { $0.title.localizedCaseInsensitiveContains(query) }
        }
        guard let book = requested ?? books.first else { return }
        debugReaderOpened = true
        if environment["BOOKREADER_OPEN_DETAIL"] != nil {
            route = .detail(book)
            return
        }
        route = ReadingPosition(book: book).map { .resume(book, $0) } ?? .read(book)
    }

    #else
    private func runDebugImportHookIfNeeded() {}
    #endif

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
    case read(Book)

    var id: String {
        switch self {
        case .detail(let book):
            "detail-\(book.id)"
        case .resume(let book, let position):
            "resume-\(book.id)-\(position.chapterIndex)-\(position.sentenceIndex)"
        case .read(let book):
            "read-\(book.id)"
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
