import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Reading position")
struct ReadingPositionTests {
    private func makeBook(progress: ReadingProgress?) throws -> Book {
        let context = ModelContext(try ModelContainer.app(inMemory: true))
        let book = Book(
            title: "Resume",
            format: "txt",
            sourcePath: "/tmp/resume/source.txt",
            sourceLanguage: "en"
        )
        context.insert(book)
        let first = Chapter(index: 0, title: "One", sentenceIDs: ["0:0", "0:1"])
        let second = Chapter(index: 1, title: "Two", sentenceIDs: (0..<5).map { "1:\($0)" })
        book.chapters = [first, second]
        book.progress = progress
        return book
    }

    @Test func targetsPersistedChapterAndSentence() throws {
        let book = try makeBook(progress: ReadingProgress(chapterIndex: 1, sentenceIndex: 3))

        let position = ReadingPosition(book: book)
        #expect(position?.chapterIndex == 1)
        #expect(position?.sentenceIndex == 3)
        #expect(position?.chapterLabel == "ch. 2 of 2")
        #expect(position?.sentenceLabel == "sentence 4 of 5")
        #expect(position?.sentenceID == SentenceID(bookID: book.id, chapter: 1, index: 3))
    }

    @Test func clampsAStaleRowToTheNearestSentence() throws {
        let book = try makeBook(progress: ReadingProgress(chapterIndex: 9, sentenceIndex: 99))

        let position = ReadingPosition(book: book)
        #expect(position?.chapterIndex == 1)
        #expect(position?.sentenceIndex == 4)
    }

    @Test func finishedAndUntouchedBooksHaveNoResumePosition() throws {
        #expect(ReadingPosition(book: try makeBook(progress: ReadingProgress(finished: true))) == nil)
        #expect(ReadingPosition(book: try makeBook(progress: nil)) == nil)
    }

    @Test func resolvesTheExactSentenceTextFromTheDocument() {
        let bookID = UUID()
        let target = SentenceID(bookID: bookID, chapter: 1, index: 2)
        let document = BookDocument(chapters: [
            BookDocument.Chapter(index: 0, title: "One", paragraphs: [
                Paragraph(sentences: [Sentence(id: SentenceID(bookID: bookID, chapter: 0, index: 0), text: "First")])
            ]),
            BookDocument.Chapter(index: 1, title: "Two", paragraphs: [
                Paragraph(sentences: (0..<4).map {
                    Sentence(
                        id: SentenceID(bookID: bookID, chapter: 1, index: $0),
                        text: "Sentence \($0)"
                    )
                })
            ])
        ])

        #expect(document.sentence(at: target)?.text == "Sentence 2")
    }
}
