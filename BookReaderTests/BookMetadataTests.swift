import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Book metadata")
struct BookMetadataTests {
    private final class BundleToken {}

    private struct Harness {
        let container: ModelContainer
        let context: ModelContext
        let book: Book
    }

    private func cp1251Data() throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: "cp1251", withExtension: "txt", subdirectory: "Fixtures/encoding")
            ?? bundle.url(forResource: "cp1251", withExtension: "txt")
        return try Data(contentsOf: #require(url))
    }

    /// A stored book folder: CP1251 source plus a `text.json` from the chosen decoding.
    private func makeHarness(storedEncoding: String.Encoding?) throws -> Harness {
        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("BookMetadataTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let source = directory.appendingPathComponent("source.txt")
        let data = try cp1251Data()
        try data.write(to: source)

        let id = UUID()
        let document = TxtImporter.parse(data: data, bookID: id, title: "Тест", encoding: storedEncoding)
        let textURL = directory.appendingPathComponent("text.json")
        try JSONEncoder().encode(document).write(to: textURL)

        let book = Book(
            id: id,
            title: "Тест",
            format: "txt",
            sourcePath: source.path,
            textPath: textURL.path,
            sourceLanguage: "uk",
            encodingOverride: nil,
            wordCount: ImportService.wordCount(of: document)
        )
        book.chapters = document.chapters.map(ImportService.chapterRow)
        context.insert(book)
        try context.save()
        return Harness(container: container, context: context, book: book)
    }

    private func storedDocument(_ book: Book) throws -> BookDocument {
        let url = try #require(book.textPath.map(URL.init(fileURLWithPath:)))
        return try JSONDecoder().decode(BookDocument.self, from: Data(contentsOf: url))
    }

    private func storedText(_ book: Book) throws -> String {
        try storedDocument(book).chapters
            .flatMap(\.paragraphs)
            .flatMap(\.sentences)
            .map(\.text)
            .joined(separator: " ")
    }

    @Test func titleEditPersistsAndKeepsEmbeddedCover() throws {
        let harness = try makeHarness(storedEncoding: nil)
        harness.book.author = "Old author"
        harness.book.coverPath = "/tmp/embedded-cover.jpg"
        harness.book.progress = ReadingProgress(chapterIndex: 0, sentenceIndex: 1)
        harness.book.updatedAt = .distantPast
        try harness.context.save()

        let draft = BookMetadataDraft(title: "  Нова назва  ", author: "   ", language: "uk", encoding: .auto)
        let result = try BookMetadata.apply(draft, document: nil, to: harness.book, in: harness.context)

        #expect(result == BookMetadata.SaveResult())
        #expect(harness.book.title == "Нова назва")
        #expect(harness.book.author == nil)
        #expect(harness.book.updatedAt > .distantPast)
        #expect(harness.book.coverPath == "/tmp/embedded-cover.jpg")
        #expect(harness.book.progress?.sentenceIndex == 1)
        #expect(harness.book.encodingOverride == nil)

        // The grid reads a fresh fetch, not this context's object.
        let reader = ModelContext(harness.container)
        let stored = try #require(try reader.fetch(FetchDescriptor<Book>()).first)
        #expect(stored.title == "Нова назва")
    }

    @Test func emptyTitleIsRejectedAndChangesNothing() throws {
        let harness = try makeHarness(storedEncoding: nil)
        let draft = BookMetadataDraft(title: "   ", author: "", language: "uk", encoding: .auto)

        #expect(throws: MetadataError.self) {
            try BookMetadata.apply(draft, document: nil, to: harness.book, in: harness.context)
        }
        #expect(harness.book.title == "Тест")
    }

    @Test func reextractionFixesMojibakeAndReportsBeforeWriting() throws {
        let harness = try makeHarness(storedEncoding: EncodingDetector.cp866)
        let broken = try storedText(harness.book)
        #expect(broken.contains("Привіт") == false)
        print("T018 before (wrong CP866): \(broken.prefix(48))")

        let textURL = try #require(harness.book.textPath.map(URL.init(fileURLWithPath:)))
        let before = try Data(contentsOf: textURL)
        let document = try ImportService.reextract(
            sourcePath: harness.book.sourcePath,
            format: "txt",
            bookID: harness.book.id,
            title: harness.book.title,
            encoding: .windowsCP1251
        )
        #expect(document.totalSentences > 0)
        // The preview is a pure parse: text.json is untouched until commit.
        #expect(try Data(contentsOf: textURL) == before)

        let draft = BookMetadataDraft(title: "Тест", author: "", language: "uk", encoding: .cp1251)
        _ = try BookMetadata.apply(draft, document: document, to: harness.book, in: harness.context)

        #expect(harness.book.encodingOverride == "cp1251")
        let fixed = try storedText(harness.book)
        #expect(fixed.contains("Привіт, світе"))
        print("T018 after (CP1251): \(fixed.prefix(48))")
        print("T018 preview sentences: \(document.totalSentences)")
        #expect(harness.book.wordCount == ImportService.wordCount(of: document))
        #expect(harness.book.chapters.count == document.chapters.count)
    }

    @Test func unchangedCountsKeepProgress() throws {
        let harness = try makeHarness(storedEncoding: nil)
        harness.book.progress = ReadingProgress(chapterIndex: 0, sentenceIndex: 1)
        try harness.context.save()

        let document = try ImportService.reextract(
            sourcePath: harness.book.sourcePath,
            format: "txt",
            bookID: harness.book.id,
            title: harness.book.title,
            encoding: .windowsCP1251
        )
        let draft = BookMetadataDraft(title: "Тест", author: "", language: "uk", encoding: .cp1251)
        let result = try BookMetadata.apply(draft, document: document, to: harness.book, in: harness.context)

        #expect(result.progressReset == false)
        #expect(harness.book.progress?.chapterIndex == 0)
        #expect(harness.book.progress?.sentenceIndex == 1)
        print("T018 progress kept: chapter \(harness.book.progress?.chapterIndex ?? -1), sentence \(harness.book.progress?.sentenceIndex ?? -1)")
    }

    @Test func changedCountsResetToTheSameChapterStart() throws {
        let harness = try makeHarness(storedEncoding: nil)
        // Pretend the stored extraction had a single-sentence chapter.
        harness.book.chapters.first?.sentenceIDs = ["0:0"]
        harness.book.progress = ReadingProgress(chapterIndex: 0, sentenceIndex: 1)
        try harness.context.save()

        let document = try ImportService.reextract(
            sourcePath: harness.book.sourcePath,
            format: "txt",
            bookID: harness.book.id,
            title: harness.book.title,
            encoding: .windowsCP1251
        )

        let draft = BookMetadataDraft(title: "Тест", author: "", language: "uk", encoding: .cp1251)
        let result = try BookMetadata.apply(draft, document: document, to: harness.book, in: harness.context)

        #expect(result.progressReset)
        #expect(result.chapterIndex == 0)
        #expect(harness.book.progress?.chapterIndex == 0)
        #expect(harness.book.progress?.sentenceIndex == 0)
        print("T018 progress reset: \(result.progressReset) -> chapter 0, sentence 0")
    }

    @Test func reextractionRejectsNonTextFormats() throws {
        let harness = try makeHarness(storedEncoding: nil)
        #expect(throws: ImportFailure.encodingUnsupported("epub")) {
            try ImportService.reextract(
                sourcePath: harness.book.sourcePath,
                format: "epub",
                bookID: harness.book.id,
                title: harness.book.title,
                encoding: .utf8
            )
        }
    }

    @Test func encodingTokensRoundTrip() {
        #expect(SourceEncoding(stored: nil) == .auto)
        #expect(SourceEncoding(stored: "cp1251") == .cp1251)
        #expect(SourceEncoding(stored: "garbage") == .auto)
        #expect(SourceEncoding.auto.stored == nil)
        #expect(SourceEncoding.cp866.stored == "cp866")
        #expect(SourceEncoding.cp866.stringEncoding == EncodingDetector.cp866)
        #expect(SourceEncoding.utf8.stringEncoding == .utf8)
    }
}
