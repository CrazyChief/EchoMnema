import CoreGraphics
import Foundation
import SwiftData
import Testing
@testable import EchoMnema

@Suite("Page layout")
struct PageLayoutEngineTests {
    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000065")!
    private let size = CGSize(width: 340, height: 560)

    private func sentence(_ index: Int, in chapter: Int) -> SentenceID {
        SentenceID(bookID: bookID, chapter: chapter, index: index)
    }

    private func blocks(paragraphs: Int, sentencesPerParagraph: Int, chapter: Int = 0) -> [PageLayoutEngine.Block] {
        (0..<paragraphs).map { paragraph in
            PageLayoutEngine.Block(segments: (0..<sentencesPerParagraph).map { sentenceIndex in
                let index = paragraph * sentencesPerParagraph + sentenceIndex
                return PageLayoutEngine.Segment(
                    text: "Sentence \(index) carries enough words to flow across a few lines of a page.",
                    sentence: sentence(index, in: chapter)
                )
            })
        }
    }

    private func expectedText(_ blocks: [PageLayoutEngine.Block]) -> String {
        blocks
            .map { $0.segments.map(\.text).joined(separator: " ") }
            .joined(separator: "\n")
    }

    private func typography(_ size: CGFloat = 19) -> PageLayoutEngine.Typography {
        PageLayoutEngine.Typography(size: size, lineHeight: 1.55, font: .serif)
    }

    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @Test func identicalInputsBreakIdenticallyAndMapEverySentence() {
        let blocks = blocks(paragraphs: 18, sentencesPerParagraph: 5)
        let first = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())
        let second = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())

        #expect(first == second)
        #expect(first.pages.count > 1)
        #expect(first.sentencePages.count == 90)
    }

    @Test func bodySizeChangesThePageCount() {
        let blocks = blocks(paragraphs: 18, sentencesPerParagraph: 5)
        let small = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography(16))
        let large = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography(26))

        #expect(large.pageCount > small.pageCount)
        print("T065 page counts: 16 pt = \(small.pageCount), 26 pt = \(large.pageCount)")
    }

    @Test func concatenatedPagesEqualTheChapterText() {
        let blocks = blocks(paragraphs: 18, sentencesPerParagraph: 5)
        let layout = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())

        #expect(layout.pages.map(\.text).joined() == layout.sourceText)
        #expect(layout.sourceText == expectedText(blocks))
        #expect(layout.pages.last?.text.isEmpty == false)
    }

    @Test func aLongURLWrapsByCharacterWithoutClipping() {
        let url = "https://example.com/" + String(repeating: "a-very-long-unbreakable-token-", count: 12)
        let blocks = [PageLayoutEngine.Block(segments: [
            PageLayoutEngine.Segment(text: url, sentence: sentence(0, in: 0)),
        ])]
        let layout = PageLayoutEngine.paginate(
            blocks: blocks,
            size: CGSize(width: 150, height: 220),
            typography: typography()
        )

        #expect(layout.pageCount > 1)
        #expect(layout.pages.map(\.text).joined() == layout.sourceText)
        #expect(layout.sourceText == url)
        #expect(layout.pages.allSatisfy { !$0.text.isEmpty })
    }

    @Test func translatedLinesCountTowardMeasuredHeight() {
        let blocks = blocks(paragraphs: 8, sentencesPerParagraph: 4)
        let original = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())

        let translated = blocks.flatMap { block -> [PageLayoutEngine.Block] in
            [
                block,
                PageLayoutEngine.Block(segments: block.segments.map { segment in
                    PageLayoutEngine.Segment(
                        text: segment.text + " Перекладений рядок додає висоту сторінки.",
                        sentence: segment.sentence,
                        translated: true
                    )
                }),
            ]
        }
        let bilingual = PageLayoutEngine.paginate(blocks: translated, size: size, typography: typography())

        #expect(bilingual.pageCount > original.pageCount)
        #expect(bilingual.sourceText.contains("Перекладений рядок"))
        #expect(bilingual.pages.map(\.text).joined() == bilingual.sourceText)
    }

    @Test func theMapUsesPageStartsAndStaysOrdered() {
        let blocks = blocks(paragraphs: 12, sentencesPerParagraph: 4)
        let layout = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())
        let pages = (0..<48).compactMap { layout.page(for: sentence($0, in: 0)) }

        #expect(pages.count == 48)
        #expect(pages == pages.sorted())
        #expect(pages.first == 0)
        #expect(pages.last == layout.pageCount - 1)
    }

    @Test func theCursorPageStaysWithTheSourceWhenTranslationFollows() {
        let id = sentence(0, in: 0)
        let text = String(repeating: "source sentence with enough words to fill a page. ", count: 60)
        let blocks = [
            PageLayoutEngine.Block(segments: [
                PageLayoutEngine.Segment(text: text, sentence: id),
            ]),
            PageLayoutEngine.Block(segments: [
                PageLayoutEngine.Segment(text: text, sentence: id, translated: true),
            ]),
        ]
        let layout = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())

        #expect(layout.pageCount > 1)
        #expect(layout.page(for: id) == 0)
    }

    @Test func pageCounterAndPrintedPageStaySeparateLabels() {
        #expect(PageLabels.screen(page: 7, of: 41, ukrainian: false) == "Page 7 of 41")
        #expect(PageLabels.screen(page: 7, of: 41, ukrainian: true) == "Сторінка 7 з 41")
        #expect(PageLabels.printed(page: 42, ukrainian: false) == "print p. 42")
        #expect(PageLabels.printed(page: 42, ukrainian: true) == "стор. 42 друк.")
        #expect(PageLabels.screen(page: 7, of: 41, ukrainian: false) != PageLabels.printed(page: 7, ukrainian: false))
    }

    @Test(.enabled(if: TestFixtures.hasBooks)) func largestBookChapterLaysOutInMeasuredTime() throws {
        let url = repositoryRoot.appendingPathComponent("debug/books/48 законів влади.pdf")
        let data = try Data(contentsOf: url)
        let document = try PdfImporter.parse(
            data: data,
            bookID: bookID,
            fallbackTitle: "48 законів влади"
        )
        let chapter = try #require(document.chapters.max { lhs, rhs in
            lhs.paragraphs.reduce(0) { $0 + $1.sentences.reduce(0) { $0 + $1.text.count } }
                < rhs.paragraphs.reduce(0) { $0 + $1.sentences.reduce(0) { $0 + $1.text.count } }
        })
        let blocks = chapter.paragraphs.map { paragraph in
            PageLayoutEngine.Block(segments: paragraph.sentences.map {
                PageLayoutEngine.Segment(text: $0.text, sentence: $0.id)
            })
        }

        let started = Date()
        let layout = PageLayoutEngine.paginate(blocks: blocks, size: size, typography: typography())
        let elapsed = Date().timeIntervalSince(started)

        print("T065 layout: \(layout.pageCount) pages for chapter \(chapter.index) in \(String(format: "%.1f", elapsed * 1000)) ms")
        #expect(layout.pageCount > 0)
        #expect(elapsed < 2)
    }

    @Test @MainActor func readingModeDefaultsToContinuousAndPersistsPerBook() throws {        #expect(ReadingMode.stored(nil) == .continuous)
        #expect(ReadingMode.stored("paginated") == .paginated)

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("PageLayoutMode-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = root.appendingPathComponent("library.store")

        do {
            let container = try ModelContainer.app(url: store)
            let context = ModelContext(container)
            let book = Book(title: "Pages", format: "txt", sourcePath: "/tmp/pages.txt", sourceLanguage: "en")
            book.settings = BookSettings(readingMode: ReadingMode.paginated.rawValue)
            context.insert(book)
            try context.save()
        }

        let container = try ModelContainer.app(url: store)
        let stored = try #require(try ModelContext(container).fetch(FetchDescriptor<Book>()).first)
        #expect(ReadingMode.stored(stored.settings?.readingMode) == .paginated)
    }
}
