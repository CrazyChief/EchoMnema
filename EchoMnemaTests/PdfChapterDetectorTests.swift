import Foundation
import PDFKit
import SwiftData
import Testing
import UIKit
@testable import EchoMnema

@Suite("PdfChapterDetector", .enabled(if: TestFixtures.hasBooks))
struct PdfChapterDetectorTests {
    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000064")!

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private struct TestPage {
        var heading: String?
        var body: [String]
    }

    private func makePDF(_ pages: [TestPage]) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
        return renderer.pdfData { context in
            for page in pages {
                context.beginPage()
                var y: CGFloat = 40
                if let heading = page.heading {
                    draw(heading, at: y, size: 22, bold: true)
                    y += 40
                }
                y = max(y, 100)
                for line in page.body {
                    draw(line, at: y, size: 12)
                    y += 18
                }
            }
        }
    }

    private func draw(_ text: String, at y: CGFloat, size: CGFloat, bold: Bool = false) {
        (text as NSString).draw(
            at: CGPoint(x: 40, y: y),
            withAttributes: [.font: bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)]
        )
    }

    private func parse(_ data: Data, title: String = "generated") throws -> (BookDocument, PdfImportReport) {
        try PdfImporter.parseWithReport(data: data, bookID: bookID, fallbackTitle: title)
    }

    private func pdfData(_ name: String) throws -> Data {
        try Data(contentsOf: repositoryRoot.appendingPathComponent("debug/books/\(name).pdf"))
    }

    /// The rule that keeps `SentenceID` stable: headings are taken in page order,
    /// front matter before the first heading is chapter 0, and each chapter's
    /// sentence indexes restart at 0. The same bytes always produce the same split.
    @Test func chapterSplitIsDeterministic() throws {
        let data = makePDF([
            TestPage(heading: "Chapter 1", body: ["The first chapter opens with a full sentence."]),
            TestPage(body: ["The first chapter continues on this second page."]),
            TestPage(heading: "Chapter 2", body: ["The second chapter opens with a full sentence."]),
            TestPage(body: ["The second chapter continues on this fourth page."]),
        ])

        let first = try parse(data).0
        let second = try parse(data).0

        #expect(first == second)
        #expect(first.chapters.map(\.index) == [0, 1])
        #expect(first.chapters.map(\.title) == ["Chapter 1", "Chapter 2"])
        #expect(first.chapters[0].paragraphs.first?.sentences.first?.id.chapter == 0)
        #expect(first.chapters[0].paragraphs.first?.sentences.first?.id.index == 0)
        #expect(first.chapters[1].paragraphs.first?.sentences.first?.id.chapter == 1)
        #expect(first.chapters[1].paragraphs.first?.sentences.first?.id.index == 0)
    }

    @Test func heuristicUsesOnlyPageStartingHeadings() throws {
        let data = makePDF([
            TestPage(heading: "Chapter 1", body: ["The first body sentence starts the page."]),
            TestPage(body: ["This page mentions Chapter 2 in its body.", "Chapter 2 is not a heading here."]),
            TestPage(heading: "PART TWO", body: ["The second part starts on this page."]),
            TestPage(body: ["A mid-page line says PART THREE but does not start the page."]),
        ])
        let pdf = try #require(PDFDocument(data: data))

        let starts = PdfChapterDetector.detect(in: pdf)

        #expect(starts == [
            PdfChapterStart(page: 0, title: "Chapter 1"),
            PdfChapterStart(page: 2, title: "PART TWO"),
        ])
    }

    @Test func allCapsFigureCaptionDoesNotBecomeAChapter() throws {
        let data = makePDF([
            TestPage(heading: "KANBAN DIAGRAM OF WORK AS IT PROGRESSES", body: [
                "The caption sits at the top of a page but carries body weight.",
            ]),
        ])
        let pdf = try #require(PDFDocument(data: data))

        #expect(PdfChapterDetector.detect(in: pdf).isEmpty)
    }

    @Test func noStructureKeepsOneChapterAndSaysSo() throws {
        let data = makePDF((1...4).map { number in
            TestPage(body: ["Body text on page \(number) is long enough to read."])
        })

        let (document, report) = try parse(data, title: "plain book")
        let pdf = try #require(PDFDocument(data: data))

        #expect(PdfChapterDetector.detect(in: pdf).isEmpty)
        #expect(document.chapters.count == 1)
        #expect(document.chapters[0].title == "plain book")
        #expect(report.detectedChapterCount == 0)
        #expect(report.chapterSummary == "no chapters found")
        #expect(document.totalSentences > 0)
        try writeEvidence("no-structure", (document, report))
    }

    @Test @MainActor func importReportCarriesTheChapterCount() async throws {
        let container = try ModelContainer.app(inMemory: true)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PdfChapterTests-\(UUID().uuidString)", isDirectory: true)
        let library = root.appendingPathComponent("Books", isDirectory: true)
        let inbox = root.appendingPathComponent("Inbox", isDirectory: true)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)

        let source = inbox.appendingPathComponent("plain.pdf")
        try makePDF((1...4).map { number in
            TestPage(body: ["Body text on page \(number) is long enough to read."])
        }).write(to: source)

        let service = ImportService(container: container, rootDirectory: library)
        var finished: ImportUpdate?
        for await update in service.importBooks(from: [source]) where update.phase == .finished {
            finished = update
        }
        let report = try #require(finished)

        #expect(report.pageCount > 0)
        #expect(report.chapterCount == 0)
        #expect(try ModelContext(container).fetch(FetchDescriptor<Book>()).first?.chapters.count == 1)
    }

    @Test func realPDFsReportChaptersAndWriteEvidence() throws {
        let business = try parse(pdfData("Business Analysis Techniques 3rd Edition"), title: "Business Analysis")
        let businessTitles = business.0.chapters.compactMap(\.title)
        let expected = [
            "STRATEGIC CONTEXT",
            "SITUATION INVESTIGATION",
            "FEASIBILITY ASSESSMENT AND BUSINESS CASE DEVELOPMENT",
            "BUSINESS PROCESS IMPROVEMENT",
            "REQUIREMENTS DEFINITION",
            "BUSINESS ACCEPTANCE TESTING",
            "BUSINESS CHANGE DEPLOYMENT",
            "STAKEHOLDER ENGAGEMENT",
        ]
        let matching = expected.filter { title in
            businessTitles.contains { $0.uppercased().contains(title) }
        }

        #expect(matching.count >= 5, "Business Analysis chapters: \(businessTitles.prefix(20))")
        #expect(business.1.detectedChapterCount >= 5)

        let laws = try parse(pdfData("48 законів влади"), title: "48 законів влади")
        let lawsPDF = try #require(PDFDocument(data: try pdfData("48 законів влади")))
        let outline = PdfChapterDetector.outlineChapters(in: lawsPDF)
        let lawsTitles = Set(laws.0.chapters.compactMap(\.title))

        #expect(!outline.isEmpty)
        #expect(laws.1.detectedChapterCount == outline.count)
        #expect(laws.0.chapters.count > 5)
        #expect(lawsTitles.contains("Подяка"))
        #expect(lawsTitles.contains("ЗАКОН 1"))
        #expect(outline.allSatisfy { lawsTitles.contains($0.title) })

        let lawsAgain = try parse(pdfData("48 законів влади"), title: "48 законів влади")
        #expect(lawsAgain.0 == laws.0)
        #expect(lawsAgain.1 == laws.1)

        let lean = try parse(pdfData("The Lean Startup - Erick Ries"), title: "The Lean Startup")
        let leanPDF = try #require(PDFDocument(data: try pdfData("The Lean Startup - Erick Ries")))
        let leanStarts = PdfChapterDetector.detect(in: leanPDF)

        #expect(lean.1.detectedChapterCount == leanStarts.count)
        if leanStarts.isEmpty {
            #expect(lean.0.chapters.count == 1)
            #expect(lean.1.chapterSummary == "no chapters found")
        } else {
            #expect(lean.0.chapters.count == leanStarts.count + (leanStarts[0].page > 0 ? 1 : 0))
        }

        try writeEvidence("business-analysis", business)
        try writeEvidence("48-laws", laws)
        try writeEvidence("lean-startup", lean)
    }

    private func writeEvidence(
        _ name: String,
        _ parsed: (BookDocument, PdfImportReport)
    ) throws {
        let directory = repositoryRoot.appendingPathComponent("debug/t064-evidence", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lines = [
            "report: \(parsed.1.chapterSummary)",
            "chapters: \(parsed.0.chapters.count)",
        ] + parsed.0.chapters.map { "\($0.index)\t\($0.title ?? "<nil>")" }
        try lines.joined(separator: "\n").write(
            to: directory.appendingPathComponent("\(name).chapters.txt"),
            atomically: true,
            encoding: .utf8
        )
    }
}
