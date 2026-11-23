import Foundation
import Testing
@testable import BookReader

@Suite("TxtImporter")
struct TxtImporterTests {
    private final class BundleToken {}

    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000011")!
    private let title = "uk-novel"

    private func fixtureData() throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: "uk-novel", withExtension: "txt", subdirectory: "Fixtures/txt")
            ?? bundle.url(forResource: "uk-novel", withExtension: "txt")
        return try Data(contentsOf: #require(url))
    }

    @Test func importsChaptersAndParagraphs() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        #expect(document.chapters.count == 3)
        #expect(document.chapters.map(\.title) == ["Розділ 1", "Розділ 2", "Глава 3"])
        #expect(document.chapters.map(\.paragraphs.count) == [2, 2, 1])
        #expect(document.totalSentences == 10)
    }

    @Test func keepsFirstAndLastSentenceText() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)
        let sentences = document.chapters.flatMap { $0.paragraphs.flatMap(\.sentences) }

        #expect(sentences.first?.text == "Місто прокидалося поволі.")
        #expect(sentences.last?.text == "Дош ущух.")
    }

    @Test func neverEmitsEmptySentences() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        for chapter in document.chapters {
            #expect(!chapter.paragraphs.isEmpty)
            for paragraph in chapter.paragraphs {
                #expect(!paragraph.sentences.isEmpty)
                #expect(paragraph.sentences.allSatisfy { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
        }
    }

    @Test func withoutHeadingsUsesFilenameAsOneChapter() {
        let document = TxtImporter.parse(
            data: Data("One line.\r\nAnother line.\r\n\r\nSecond paragraph.".utf8),
            bookID: bookID,
            title: "my-book"
        )

        #expect(document.chapters.count == 1)
        #expect(document.chapters[0].title == "my-book")
        #expect(document.chapters[0].paragraphs.count == 2)
        #expect(document.chapters[0].paragraphs[0].sentences.map(\.text) == ["One line.", "Another line."])
    }

    @Test func joinsWordWrappedByHyphen() {
        let document = TxtImporter.parse(
            data: Data("Це сво-\nїм словом. Будь-який інший.".utf8),
            bookID: bookID,
            title: "wrapped"
        )

        let sentences = document.chapters[0].paragraphs[0].sentences.map(\.text)
        #expect(sentences == ["Це своїм словом.", "Будь-який інший."])
    }

    @Test func keepsHyphenInCapitalisedCompoundAcrossALine() {
        #expect(TxtImporter.joiningLines(["Доу-", "Джонса"], separator: " ") == "Доу-Джонса")
        #expect(TxtImporter.joiningLines(["Нью- Йорку"], separator: " ") == "Нью-Йорку")
    }

    @Test func bareNumberStartsAChapter() {
        let document = TxtImporter.parse(
            data: Data("1\n\nFirst body.\n\n2\n\nSecond body.".utf8),
            bookID: bookID,
            title: "numbered"
        )

        #expect(document.chapters.count == 2)
        #expect(document.chapters.map(\.title) == ["1", "2"])
        #expect(document.chapters[0].paragraphs[0].sentences[0].text == "First body.")
    }

    @Test func sentenceIDsFollowChapters() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        #expect(document.sentence(at: SentenceID(bookID: bookID, chapter: 2, index: 1))?.text == "Дош ущух.")
    }

    @Test func sentenceIDsAreUniqueAcrossParagraphs() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        for chapter in document.chapters {
            let ids = chapter.paragraphs.flatMap { $0.sentences.map(\.id) }
            #expect(Set(ids).count == ids.count)
        }
        let first = document.chapters[0].paragraphs
        #expect(first[1].sentences[0].id.index == first[0].sentences.count)
    }

    @Test func importsFiveMegabytesInUnderTwoSeconds() {
        let paragraph = String(repeating: "Місто прокидалося поволі. Туман стелився над рікою. ", count: 3)
        var text = ""
        while text.utf8.count < 5_000_000 { text += paragraph + "\n\n" }

        let start = ContinuousClock.now
        let document = TxtImporter.parse(data: Data(text.utf8), bookID: bookID, title: "big")
        let elapsed = ContinuousClock.now - start

        #expect(document.chapters.count == 1)
        #expect(document.totalSentences > 20_000)
        #expect(elapsed < .seconds(2), "5 MB import took \(elapsed)")
    }
}
