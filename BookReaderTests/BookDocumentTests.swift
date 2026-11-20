import Foundation
import Testing
@testable import BookReader

@Suite("BookDocument")
struct BookDocumentTests {
    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000009")!

    private func fixture() -> BookDocument {
        BookDocument(chapters: [
            BookDocument.Chapter(
                index: 0,
                title: "One",
                paragraphs: [
                    Paragraph(sentences: [
                        Sentence(id: SentenceID(bookID: bookID, chapter: 0, index: 0), text: "Alpha."),
                        Sentence(id: SentenceID(bookID: bookID, chapter: 0, index: 1), text: "Beta."),
                    ]),
                    Paragraph(sentences: [
                        Sentence(id: SentenceID(bookID: bookID, chapter: 0, index: 2), text: "Gamma."),
                    ]),
                ]
            ),
            BookDocument.Chapter(
                index: 1,
                title: nil,
                paragraphs: [
                    Paragraph(sentences: [
                        Sentence(id: SentenceID(bookID: bookID, chapter: 1, index: 0), text: "Delta."),
                    ]),
                ]
            ),
        ])
    }

    @Test func encodesAndDecodesRoundTrip() throws {
        let document = fixture()
        let data = try JSONEncoder().encode(document)
        let decoded = try JSONDecoder().decode(BookDocument.self, from: data)

        #expect(decoded == document)
        #expect(decoded.totalSentences == 4)
    }

    @Test func sentenceLookupReturnsTheSameText() {
        let document = fixture()
        let id = SentenceID(bookID: bookID, chapter: 1, index: 0)

        #expect(document.sentence(at: id)?.text == "Delta.")
        #expect(document.chapterIndex(for: id) == 1)
    }

    @Test func missingSentenceReturnsNil() {
        let document = fixture()
        let missing = SentenceID(bookID: bookID, chapter: 0, index: 99)

        #expect(document.sentence(at: missing) == nil)
        #expect(document.chapterIndex(for: missing) == -1)
    }

    @Test func encodedJSONIsPlainIndices() throws {
        let data = try JSONEncoder().encode(fixture())
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let chapters = try #require(json["chapters"] as? [[String: Any]])
        #expect(chapters.count == 2)
        #expect(chapters[0]["index"] as? Int == 0)
        #expect(chapters[1]["index"] as? Int == 1)

        let paragraphs = try #require(chapters[0]["paragraphs"] as? [[String: Any]])
        let sentences = try #require(paragraphs[0]["sentences"] as? [[String: Any]])
        let sentenceID = try #require(sentences[0]["id"] as? [String: Any])
        #expect(sentenceID["chapter"] as? Int == 0)
        #expect(sentenceID["index"] as? Int == 0)
        #expect(sentenceID["bookID"] as? String == bookID.uuidString)
        #expect(sentences[0]["text"] as? String == "Alpha.")

        let encoded = String(decoding: data, as: UTF8.self)
        #expect(!encoded.contains("Swift."))
        #expect(!encoded.contains("BookReader."))
    }
}
