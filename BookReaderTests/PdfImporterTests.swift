import Foundation
import Testing
import UIKit
@testable import BookReader

@Suite("PdfImporter")
struct PdfImporterTests {
    private final class BundleToken {}

    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000014")!

    private func fixtureData(_ name: String) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: name, withExtension: "pdf", subdirectory: "Fixtures/pdf")
            ?? bundle.url(forResource: name, withExtension: "pdf")
        return try Data(contentsOf: #require(url))
    }

    private func allSentences(_ document: BookDocument) -> [String] {
        document.chapters.flatMap { $0.paragraphs.flatMap { $0.sentences.map(\.text) } }
    }

    @Test func textFixtureImportsMoreThanOneHundredSentences() throws {
        let document = try PdfImporter.parse(
            data: try fixtureData("text"),
            bookID: bookID,
            fallbackTitle: "text"
        )

        #expect(document.chapters.count == 1)
        #expect(document.chapters[0].title == "text")
        #expect(document.chapters[0].paragraphs.count == 6)
        #expect(document.totalSentences > 100)
    }

    @Test func dropsRepeatedRunningHeader() throws {
        let document = try PdfImporter.parse(
            data: try fixtureData("text"),
            bookID: bookID,
            fallbackTitle: "text"
        )

        #expect(!allSentences(document).contains { $0.contains("Running Header") })
    }

    @Test func scannedFixtureThrowsNeedsOCR() throws {
        let data = try fixtureData("scanned")

        #expect(throws: ImportError.needsOCR) {
            _ = try PdfImporter.parse(data: data, bookID: bookID, fallbackTitle: "scanned")
        }
    }

    @Test func needsOCRMessageIsReaderFacing() {
        let message = ImportError.needsOCR.errorDescription ?? ""

        #expect(message.localizedCaseInsensitiveContains("scanned"))
        #expect(message.localizedCaseInsensitiveContains("OCR"))
    }

    @Test func unreadableDataIsRejected() {
        #expect(throws: ImportError.unreadable) {
            _ = try PdfImporter.parse(
                data: Data("not a pdf".utf8),
                bookID: bookID,
                fallbackTitle: "broken"
            )
        }
    }

    @Test func importsTwoHundredPagesOffTheMainThread() async throws {
        let data = makePDF(pageCount: 200)

        let (document, offMainThread) = try await Importer().parse(data, bookID: bookID)

        #expect(offMainThread)
        #expect(document.chapters[0].paragraphs.count == 200)
        #expect(document.totalSentences == 600)
    }

    private actor Importer {
        func parse(_ data: Data, bookID: UUID) throws -> (BookDocument, Bool) {
            let offMainThread = !Thread.isMainThread
            let document = try PdfImporter.parse(data: data, bookID: bookID, fallbackTitle: "large")
            return (document, offMainThread)
        }
    }

    @Test func joinsWordSplitAcrossAPageBoundary() throws {
        let document = try PdfImporter.parse(
            data: makeHyphenatedPagePDF(),
            bookID: bookID,
            fallbackTitle: "hyphen"
        )

        let sentences = allSentences(document)
        #expect(sentences.contains { $0.contains("своїм") })
        #expect(!sentences.contains { $0.contains("сво-") })
    }

    private func makeHyphenatedPagePDF() -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        return renderer.pdfData { context in
            context.beginPage()
            ("Перше речення закінчується на сво-" as NSString).draw(
                at: CGPoint(x: 40, y: 40),
                withAttributes: [.font: UIFont.systemFont(ofSize: 12)]
            )
            context.beginPage()
            ("їм і продовжується далі." as NSString).draw(
                at: CGPoint(x: 40, y: 40),
                withAttributes: [.font: UIFont.systemFont(ofSize: 12)]
            )
        }
    }

    private func makePDF(pageCount: Int) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        return renderer.pdfData { context in
            for page in 0..<pageCount {
                context.beginPage()
                let text = "Page \(page + 1) line one. Page \(page + 1) line two. Page \(page + 1) line three."
                (text as NSString).draw(
                    at: CGPoint(x: 40, y: 40),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 12)]
                )
            }
        }
    }
}
