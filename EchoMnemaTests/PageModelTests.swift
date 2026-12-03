import AVFoundation
import Foundation
import PDFKit
import SwiftData
import Testing
import UIKit
@testable import EchoMnema

@Suite("Page model", .enabled(if: TestFixtures.hasBooks))
@MainActor
struct PageModelTests {
    private final class BundleToken {}

    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000062")!

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func pdfData(_ name: String) throws -> Data {
        try Data(contentsOf: repositoryRoot.appendingPathComponent("debug/books/\(name).pdf"))
    }

    @Test func pageCountMatchesPDFKit() throws {
        let data = try pdfData("48 законів влади")
        let pdf = try #require(PDFDocument(data: data))

        let document = try PdfImporter.parse(data: data, bookID: bookID, fallbackTitle: "48 законів влади")

        #expect(document.pageCount == pdf.pageCount)
    }

    @Test func pdfParagraphsCarryTheirPageAndUkrainianLabel() throws {
        let document = try PdfImporter.parse(
            data: try pdfData("48 законів влади"),
            bookID: bookID,
            fallbackTitle: "48 законів влади"
        )
        let paragraphs = document.chapters[0].paragraphs
        let first = try #require(paragraphs.first?.sentences.first?.id)
        let firstPage = try #require(paragraphs.first?.page)

        #expect(document.page(for: first) == firstPage + 1)
        #expect(document.pageLabel(for: first, language: "und") == "Стор. \(firstPage + 1) з \(document.pageCount)")
        #expect(document.pageLabel(for: nil, language: "und") == nil)
    }

    @Test func englishPDFUsesEnglishPageTerm() throws {
        let document = try PdfImporter.parse(
            data: try pdfData("The Lean Startup - Erick Ries"),
            bookID: bookID,
            fallbackTitle: "The Lean Startup"
        )
        let first = try #require(document.chapters[0].paragraphs.first?.sentences.first?.id)
        let firstPage = try #require(document.chapters[0].paragraphs.first?.page)

        #expect(document.pageLabel(for: first, language: "und") == "Page \(firstPage + 1) of \(document.pageCount)")
    }

    /// The shape written before T062: `Paragraph` had no `page` key.
    @Test func legacyTextJSONWithoutPageStillDecodes() throws {
        let legacy = LegacyDocument(chapters: [
            .init(title: "Old", paragraphs: [
                .init(sentences: [
                    .init(
                        id: SentenceID(bookID: bookID, chapter: 0, index: 0),
                        text: "Старий текст."
                    ),
                ]),
            ]),
        ])
        let data = try JSONEncoder().encode(legacy)

        let document = try JSONDecoder().decode(BookDocument.self, from: data)
        let id = try #require(document.chapters.first?.paragraphs.first?.sentences.first?.id)

        #expect(document.chapters.first?.paragraphs.first?.page == nil)
        #expect(document.pageCount == 0)
        #expect(document.page(for: id) == nil)
        #expect(document.pageLabel(for: id, language: "uk") == nil)
    }

    @Test func txtImporterLeavesPagesNil() {
        let document = TxtImporter.parse(
            data: Data("Перше речення. Друге речення.\n\nТретє речення.".utf8),
            bookID: bookID,
            title: "plain"
        )
        let id = document.chapters[0].paragraphs[0].sentences[0].id

        #expect(document.chapters.allSatisfy { $0.paragraphs.allSatisfy { $0.page == nil } })
        #expect(document.pageCount == 0)
        #expect(document.pageLabel(for: id, language: "uk") == nil)
    }

    @Test func importReportsAndPersistsThePageCount() async throws {
        let container = try ModelContainer.app(inMemory: true)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PageModelTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let library = root.appendingPathComponent("Books", isDirectory: true)
        let service = ImportService(container: container, rootDirectory: library)

        let data = try pdfData("48 законів влади")
        let inbox = root.appendingPathComponent("inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let source = inbox.appendingPathComponent("48 законів влади.pdf")
        try data.write(to: source)

        var finished: ImportUpdate?
        for await update in service.importBooks(from: [source]) where update.phase == .finished {
            finished = update
        }
        let report = try #require(finished)
        let pdf = try #require(PDFDocument(data: data))
        let book = try #require(try ModelContext(container).fetch(FetchDescriptor<Book>()).first)

        #expect(report.pageCount == pdf.pageCount)
        #expect(book.pageCount == pdf.pageCount)
    }

    /// Now Playing reads the same projection as the reader for the same sentence.
    @Test func nowPlayingRepeatsTheReaderPage() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PageModelNowPlaying-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let container = try ModelContainer.app(url: root.appendingPathComponent("library.store"))
        let context = ModelContext(container)

        let book = Book(
            id: bookID,
            title: "Three pages",
            format: "pdf",
            sourcePath: root.appendingPathComponent("source.pdf").path,
            sourceLanguage: "und",
            pageCount: 3
        )
        book.chapters = [Chapter(index: 0, title: "Three pages", sentenceIDs: ["0:0", "0:1", "0:2"])]
        context.insert(book)
        try context.save()

        func sentence(_ index: Int, page: Int) -> Paragraph {
            Paragraph(
                sentences: [Sentence(id: SentenceID(bookID: bookID, chapter: 0, index: index), text: "Sentence \(index).")],
                page: page
            )
        }
        let document = BookDocument(chapters: [
            BookDocument.Chapter(index: 0, title: "Three pages", paragraphs: [
                sentence(0, page: 0), sentence(1, page: 1), sentence(2, page: 2),
            ]),
        ])

        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(
                engine: engine,
                cache: AudioCache(root: root.appendingPathComponent("audio", isDirectory: true))
            ),
            graph: AudioGraph(output: .offline),
            voice: FakeTTSEngine.defaultVoiceID
        )
        let controller = NowPlayingController(configuresSystemIntegration: false)
        controller.adopt(
            coordinator: coordinator,
            book: book,
            document: document,
            context: context,
            voiceName: "Fake English"
        )

        let id = document.chapters[0].paragraphs[2].sentences[0].id
        controller.seek(to: id)

        #expect(controller.snapshot.pageLabel == document.pageLabel(for: id, language: book.sourceLanguage))
        #expect(controller.snapshot.pageLabel == "Page 3 of 3")
    }
}

/// Mirrors the pre-T062 on-disk shape, which has no `page` key.
private struct LegacyDocument: Encodable {
    struct Chapter: Encodable {
        let index = 0
        let title: String
        let paragraphs: [Paragraph]
    }

    struct Paragraph: Encodable {
        let sentences: [Sentence]
    }

    let chapters: [Chapter]
}
