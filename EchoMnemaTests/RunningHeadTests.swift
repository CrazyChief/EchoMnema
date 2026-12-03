import Foundation
import PDFKit
import SwiftData
import Testing
import UIKit
@testable import EchoMnema

@Suite("Running heads")
@MainActor
struct RunningHeadTests {
    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000063")!

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private struct TestPage {
        var header: String?
        var body: [String]
        var footer: String?
    }

    private func makePDF(_ pages: [TestPage]) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        return renderer.pdfData { context in
            for page in pages {
                context.beginPage()
                var y: CGFloat = 40
                if let header = page.header {
                    draw(header, at: y)
                    y += 28
                }
                y = max(y, 120)
                for line in page.body {
                    draw(line, at: y)
                    y += 18
                }
                if let footer = page.footer {
                    draw(footer, at: 740)
                }
            }
        }
    }

    private func draw(_ text: String, at y: CGFloat) {
        (text as NSString).draw(
            at: CGPoint(x: 40, y: y),
            withAttributes: [.font: UIFont.systemFont(ofSize: 12)]
        )
    }

    private func parse(_ data: Data, title: String = "generated") throws -> (BookDocument, PdfImportReport) {
        try PdfImporter.parseWithReport(data: data, bookID: bookID, fallbackTitle: title)
    }

    private func paragraphs(_ document: BookDocument) -> [String] {
        document.chapters.flatMap { chapter in
            chapter.paragraphs.map { paragraph in
                paragraph.sentences.map(\.text).joined(separator: " ")
            }
        }
    }

    private func pageNumberOnly(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^\d{1,4}$"#, options: .regularExpression) != nil
    }

    @Test func dropsUniqueFooterPageNumbers() throws {
        let pages = (1...5).map { number in
            TestPage(
                body: ["Body line one on page \(number).", "Body line two on page \(number)."],
                footer: "\(number)"
            )
        }
        let (document, report) = try parse(makePDF(pages))

        #expect(paragraphs(document).allSatisfy { !pageNumberOnly($0) })
        #expect(report.removedLineCount == 5)
        #expect(report.examples == ["1", "2", "3"])
    }

    @Test func dropsAlternatingRunningHeadsThatChangePerChapter() throws {
        let pages = (1...6).map { number in
            TestPage(
                header: number <= 3 ? "Розділ 3" : "Частина II",
                body: ["Body line on page \(number)."],
                footer: "\(number)"
            )
        }
        let text = paragraphs(try parse(makePDF(pages)).0).joined(separator: " ")

        #expect(!text.contains("Розділ 3"))
        #expect(!text.contains("Частина II"))
        #expect(text.contains("Body line on page 6."))
    }

    @Test func twoPageDocumentKeepsAllText() throws {
        let pages = (1...2).map { number in
            TestPage(header: "Same Head", body: ["Body on page \(number)."], footer: "\(number)")
        }
        let (document, report) = try parse(makePDF(pages))
        let text = paragraphs(document).joined(separator: " ")

        #expect(report.removedLineCount == 0)
        #expect(text.contains("Same Head"))
        #expect(text.contains("Body on page 1."))
        #expect(text.contains("Body on page 2."))
    }

    @Test func shortRepeatedBodyLineOutsideTheBandsSurvives() throws {
        let body = ["First line.", "Note.", "Last line."]
        let pages = (1...4).map { number in
            TestPage(header: "Running Head", body: body, footer: "\(number)")
        }
        let text = paragraphs(try parse(makePDF(pages)).0).joined(separator: " ")

        #expect(text.contains("First line."))
        #expect(text.contains("Note."))
        #expect(text.contains("Last line."))
    }

    @Test func dropsBandLineThatRepeatsTheChapterTitle() throws {
        let title = "EchoMnema Running Header"
        var pages = (1...4).map { number in
            TestPage(header: nil, body: ["Body on page \(number)."], footer: "\(number)")
        }
        pages[1].header = title
        let (document, report) = try parse(makePDF(pages), title: title)
        let text = paragraphs(document).joined(separator: " ")

        #expect(!text.contains(title))
        #expect(report.removedLineCount == 5)
    }

    @Test(.enabled(if: TestFixtures.hasBooks)) func realPDFsContainNoPageNumberOnlyParagraph() throws {
        let names = [
            "48 законів влади",
            "ФУНДАМЕНТАЛЬНИЙ ТА ТЕХНІЧНИЙ АНАЛІЗИ МІЖНАРОДНИХ РИНКІВ",
        ]
        let evidenceDirectory = repositoryRoot.appendingPathComponent("debug/t063-evidence", isDirectory: true)
        try FileManager.default.createDirectory(at: evidenceDirectory, withIntermediateDirectories: true)

        for name in names {
            let data = try Data(contentsOf: repositoryRoot.appendingPathComponent("debug/books/\(name).pdf"))
            let (document, report) = try parse(data, title: name)
            let numberOnly = paragraphs(document).filter(pageNumberOnly)

            #expect(numberOnly.isEmpty, "\(name) still has page-number paragraphs: \(numberOnly.prefix(3))")
            #expect(report.removedLineCount > 0, "\(name) removed nothing")
            #expect(report.examples.count == 3, "\(name) report examples: \(report.examples)")

            // Ignored folder: the exact text.json the importer would write, for the
            // verification grep, plus the report line a reader would see.
            try JSONEncoder().encode(document)
                .write(to: evidenceDirectory.appendingPathComponent("\(name).text.json"))
            try (report.summary ?? "nothing removed")
                .write(
                    to: evidenceDirectory.appendingPathComponent("\(name).report.txt"),
                    atomically: true,
                    encoding: .utf8
                )
        }
    }

    @Test func stripsFooterNumberGluedToTheLastFootnoteLine() throws {
        let pages = (1...4).map { number in
            TestPage(body: ["Body on page \(number)."], footer: "Footnote text. - 358 P.\(number)")
        }
        let (document, report) = try parse(makePDF(pages))
        let text = paragraphs(document).joined(separator: " ")

        #expect(text.contains("Footnote text. - 358 P."))
        #expect((1...4).allSatisfy { !text.contains("P.\($0)") })
        #expect(report.removedLineCount == 4)
    }

    @Test func importReportCarriesTheRemovedLines() async throws {
        let container = try ModelContainer.app(inMemory: true)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("RunningHeadTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let library = root.appendingPathComponent("Books", isDirectory: true)
        let inbox = root.appendingPathComponent("Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)

        let pages = (1...4).map { number in
            TestPage(header: "Running Head", body: ["Body on page \(number)."], footer: "\(number)")
        }
        let source = inbox.appendingPathComponent("running-heads.pdf")
        try makePDF(pages).write(to: source)

        let service = ImportService(container: container, rootDirectory: library)
        var finished: ImportUpdate?
        for await update in service.importBooks(from: [source]) where update.phase == .finished {
            finished = update
        }
        let report = try #require(finished)

        #expect(report.removedLineCount == 8)
        #expect(report.removedLineExamples.count == 3)
        #expect(report.removedLineExamples.contains("Running Head"))
    }
}
