import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Model schema")
struct ModelSchemaTests {
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer.app(inMemory: true)
    }

    @Test func bookRoundTripsWithRelationships() throws {
        let container = try makeContainer()

        let book = Book(
            title: "Dune",
            author: "Frank Herbert",
            format: "epub",
            sourcePath: "/Books/dune/source.epub",
            sourceLanguage: "en",
            wordCount: 1_000
        )
        book.chapters = (0..<3).map {
            Chapter(index: $0, title: "Chapter \($0 + 1)", sentenceIDs: ["\($0)-0", "\($0)-1"], wordCount: 300)
        }
        let scienceFiction = Tag(name: "sci-fi")
        let favorite = Tag(name: "favorite", color: "#FFCC00")
        let fiction = Category(name: "Fiction", order: 0)
        book.tags = [scienceFiction, favorite]
        book.categories = [fiction]
        book.progress = ReadingProgress(chapterIndex: 1, sentenceIndex: 2, audioSeconds: 3.5)

        let writer = ModelContext(container)
        writer.insert(book)
        try writer.save()

        // Re-fetch through a fresh context to prove the rows persisted.
        let reader = ModelContext(container)
        let books = try reader.fetch(FetchDescriptor<Book>())
        #expect(books.count == 1)

        let stored = try #require(books.first)
        #expect(stored.title == "Dune")
        #expect(stored.chapters.count == 3)
        #expect(Set(stored.chapters.map(\.index)) == [0, 1, 2])
        #expect(stored.tags.count == 2)
        #expect(stored.categories.count == 1)
        #expect(stored.progress?.chapterIndex == 1)
        #expect(stored.progress?.sentenceIndex == 2)
        #expect(stored.categories.first?.books.count == 1)
        #expect(stored.tags.allSatisfy { $0.books.count == 1 })
    }

    @Test func deletingBookCascadesToChapters() throws {
        let container = try makeContainer()

        let bookRule = try #require(
            container.schema.entities.first { $0.name == "Book" }?
                .relationships.first { $0.name == "chapters" }?.deleteRule
        )
        #expect(bookRule == .cascade)

        let book = Book(title: "Cascade", format: "txt", sourcePath: "/Books/cascade/source.txt", sourceLanguage: "en")
        book.chapters = (0..<3).map { Chapter(index: $0) }
        book.progress = ReadingProgress()
        book.settings = BookSettings()

        let writer = ModelContext(container)
        writer.insert(book)
        try writer.save()
        #expect(try writer.fetchCount(FetchDescriptor<Chapter>()) == 3)

        book.delete(from: writer)
        try writer.save()

        let reader = ModelContext(container)
        #expect(try reader.fetchCount(FetchDescriptor<Book>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<Chapter>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<ReadingProgress>()) == 0)
        #expect(try reader.fetchCount(FetchDescriptor<BookSettings>()) == 0)
    }
}
