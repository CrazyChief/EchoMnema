import SwiftData
import SwiftUI

/// Encoding choices for a plain-text source. Stored by `rawValue` on `Book`;
/// `nil` on the book means Auto.
enum SourceEncoding: String, CaseIterable, Identifiable {
    case auto
    case utf8
    case cp1251
    case cp866
    case utf16

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: "Auto"
        case .utf8: "UTF-8"
        case .cp1251: "CP1251"
        case .cp866: "CP866"
        case .utf16: "UTF-16"
        }
    }

    /// `nil` hands the decision back to `EncodingDetector`.
    var stringEncoding: String.Encoding? {
        switch self {
        case .auto: nil
        case .utf8: .utf8
        case .cp1251: .windowsCP1251
        case .cp866: EncodingDetector.cp866
        case .utf16: .utf16
        }
    }

    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .auto
    }

    var stored: String? { self == .auto ? nil : rawValue }
}

/// What the sheet edits. Nothing touches the book until Save.
struct BookMetadataDraft {
    var title: String
    var author: String
    var language: String
    var encoding: SourceEncoding
    var category: Category?
    var tags: [String]

    init(
        title: String,
        author: String,
        language: String,
        encoding: SourceEncoding,
        category: Category? = nil,
        tags: [String] = []
    ) {
        self.title = title
        self.author = author
        self.language = language
        self.encoding = encoding
        self.category = category
        self.tags = tags
    }

    init(book: Book) {
        self.init(
            title: book.title,
            author: book.author ?? "",
            language: book.sourceLanguage,
            encoding: SourceEncoding(stored: book.encodingOverride),
            category: book.categories.first,
            tags: book.tags.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                .map(\.name)
        )
    }
}

/// Persists a draft and, when the encoding changed, the replacement extraction.
@MainActor
enum BookMetadata {
    struct SaveResult: Equatable {
        var progressReset = false
        var chapterIndex: Int?
    }

    /// Source languages offered by the metadata sheet (design-spec §5.2).
    static let languages = ["en", "uk", "de", "fr", "es", "pl"]

    static func apply(
        _ draft: BookMetadataDraft,
        document: BookDocument?,
        to book: Book,
        in context: ModelContext
    ) throws -> SaveResult {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw MetadataError.missingTitle }
        let author = draft.author.trimmingCharacters(in: .whitespacesAndNewlines)

        book.title = title
        book.author = author.isEmpty ? nil : author
        book.sourceLanguage = draft.language
        book.encodingOverride = draft.encoding.stored
        // An embedded cover is kept, never replaced. The generated cover is derived
        // from the title at render time, so bumping `updatedAt` is enough.
        book.categories = draft.category.map { [$0] } ?? []
        book.tags = try TagStore.resolve(draft.tags, in: context)

        var result = SaveResult()
        if let document {
            let directory = URL(fileURLWithPath: book.sourcePath).deletingLastPathComponent()
            let textURL = book.textPath.map(URL.init(fileURLWithPath:))
                ?? directory.appendingPathComponent("text.json")
            // Write first: a failed write leaves the old extraction and its rows intact.
            try JSONEncoder().encode(document).write(to: textURL, options: .atomic)
            book.textPath = textURL.path

            let oldCounts = book.chapters.sorted { $0.index < $1.index }.map(\.sentenceIDs.count)
            let newCounts = document.chapters.map { chapter in
                chapter.paragraphs.reduce(0) { $0 + $1.sentences.count }
            }

            let oldChapters = book.chapters
            book.chapters = []
            for chapter in oldChapters { context.delete(chapter) }
            book.chapters = document.chapters.map(ImportService.chapterRow)
            book.wordCount = ImportService.wordCount(of: document)

            if oldCounts != newCounts, let progress = book.progress {
                // A new segmentation renumbers sentences. Keeping the stored index
                // would land mid-paragraph, so restart at the same chapter.
                progress.chapterIndex = min(max(progress.chapterIndex, 0), max(document.chapters.count - 1, 0))
                progress.sentenceIndex = 0
                progress.updatedAt = .now
                result.progressReset = true
                result.chapterIndex = progress.chapterIndex
            }
        }

        book.updatedAt = .now
        try context.save()
        return result
    }
}

enum MetadataError: LocalizedError {
    case missingTitle

    var errorDescription: String? {
        switch self {
        case .missingTitle: "A book needs a title."
        }
    }
}

/// Sheet with the book's editable metadata. Encoding changes are previewed
/// and confirmed by sentence count before `text.json` is rewritten.
struct MetadataEditorView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let book: Book

    @State private var title: String
    @State private var author: String
    @State private var language: String
    @State private var encoding: SourceEncoding
    @State private var category: Category?
    @State private var tags: [String]
    @State private var pending: PendingReextraction?
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var resetChapter: Int?

    init(book: Book) {
        self.book = book
        _title = State(initialValue: book.title)
        _author = State(initialValue: book.author ?? "")
        _language = State(initialValue: book.sourceLanguage)
        _encoding = State(initialValue: SourceEncoding(stored: book.encodingOverride))
        _category = State(initialValue: book.categories.first)
        _tags = State(
            initialValue: book.tags.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                .map(\.name)
        )
    }

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.lg) {
                    formField("Title") {
                        FLXTextField("Title", text: $title)
                    }

                    formField("Author") {
                        FLXTextField("Author", text: $author)
                    }

                    formField("Source language") {
                        FLXPicker(languageName(language), selection: $language) {
                            ForEach(languageOptions, id: \.self) { code in
                                Text(languageName(code)).tag(code)
                            }
                        }
                    }

                    formField("Encoding") {
                        FLXPicker(encoding.label, selection: $encoding) {
                            ForEach(SourceEncoding.allCases) { option in
                                Text(option.label).tag(option)
                            }
                        }
                        .disabled(book.format != "txt")
                    }

                    if book.format != "txt" {
                        Text("Encoding applies to plain-text books. \(book.format.uppercased()) carries its own.")
                            .flxFont(.caption)
                            .foregroundStyle(theme.colors.mutedForeground)
                    }

                    formField("Category") {
                        CategoryPicker(selection: $category)
                    }

                    formField("Tags") {
                        TagEditor(tags: $tags)
                    }
                }
                .padding(FLXSpacing.xl)
            }

            actions
        }
        .background(theme.colors.background.ignoresSafeArea())
        .confirmationDialog(
            "Re-extract with \(encoding.label)?",
            isPresented: reextractionConfirmation,
            titleVisibility: .visible
        ) {
            Button("Re-extract") {
                if let pending { commit(document: pending.document) }
            }
            Button("Cancel", role: .cancel) { pending = nil }
        } message: {
            Text("^[\(pending?.sentenceCount ?? 0) sentence](inflect: true) across ^[\(pending?.chapterCount ?? 0) chapter](inflect: true). Progress stays only when chapter and sentence counts do not change.")
        }
        .alert("Reading progress reset", isPresented: progressResetPresented) {
            Button("Done") { dismiss() }
        } message: {
            Text("Sentence numbering changed, so the book now starts at the beginning of chapter \((resetChapter ?? 0) + 1).")
        }
        .alert("Couldn't save", isPresented: errorPresented) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var actions: some View {
        HStack(spacing: FLXSpacing.md) {
            FLXButton("Cancel", variant: .secondary) { dismiss() }

            Spacer(minLength: 0)

            if isWorking {
                Text("Re-extracting…")
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
            }

            FLXButton("Save") { save() }
                .flxShadow(.glow)
                .disabled(isWorking)
        }
        .padding(FLXSpacing.lg)
        .background(theme.colors.background)
    }

    private func formField<Control: View>(
        _ label: LocalizedStringKey,
        @ViewBuilder control: () -> Control
    ) -> some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text(label)
                .flxFont(.footnote)
                .foregroundStyle(theme.colors.mutedForeground)
            control()
        }
    }

    // MARK: Save

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = MetadataError.missingTitle.localizedDescription
            return
        }

        let encodingChanged = encoding != SourceEncoding(stored: book.encodingOverride)
        guard book.format == "txt", encodingChanged else {
            commit(document: nil)
            return
        }

        let sourcePath = book.sourcePath
        let bookID = book.id
        let forced = encoding.stringEncoding
        isWorking = true
        Task {
            do {
                let document = try await Task.detached(priority: .userInitiated) {
                    try ImportService.reextract(
                        sourcePath: sourcePath,
                        format: "txt",
                        bookID: bookID,
                        title: trimmed,
                        encoding: forced
                    )
                }.value
                pending = PendingReextraction(document: document)
            } catch {
                errorMessage = error.localizedDescription
            }
            isWorking = false
        }
    }

    private func commit(document: BookDocument?) {
        let draft = BookMetadataDraft(
            title: title,
            author: author,
            language: language,
            encoding: encoding,
            category: category,
            tags: tags
        )
        do {
            let result = try BookMetadata.apply(draft, document: document, to: book, in: modelContext)
            pending = nil
            if result.progressReset {
                resetChapter = result.chapterIndex
            } else {
                dismiss()
            }
        } catch {
            modelContext.rollback()
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Bindings and labels

    private var reextractionConfirmation: Binding<Bool> {
        Binding(
            get: { pending != nil },
            set: { if !$0 { pending = nil } }
        )
    }

    private var progressResetPresented: Binding<Bool> {
        Binding(
            get: { resetChapter != nil },
            set: { if !$0 { resetChapter = nil } }
        )
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private var languageOptions: [String] {
        var options = BookMetadata.languages
        if !options.contains(language) { options.insert(language, at: 0) }
        return options
    }

    private func languageName(_ code: String) -> String {
        code == "und"
            ? "Unknown"
            : (Locale.current.localizedString(forLanguageCode: code)?.capitalized ?? code.uppercased())
    }
}

private struct PendingReextraction {
    let document: BookDocument

    var sentenceCount: Int { document.totalSentences }
    var chapterCount: Int { document.chapters.count }
}
