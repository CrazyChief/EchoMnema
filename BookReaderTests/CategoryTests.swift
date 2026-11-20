import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Categories")
struct CategoryTests {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer.app(inMemory: true))
    }

    private func makeBook(_ title: String) -> Book {
        Book(
            title: title,
            format: "txt",
            sourcePath: "/tmp/\(UUID().uuidString)/source.txt",
            sourceLanguage: "uk"
        )
    }

    private func insert(_ books: [Book], in context: ModelContext) throws {
        for book in books { context.insert(book) }
        try context.save()
    }

    @Test func assignmentKeepsExactlyOnePrimaryCategory() throws {
        let context = try makeContext()
        let tech = try CategoryStore.create("Tech", in: context)
        _ = try CategoryStore.create("Fiction", in: context)
        let books = [makeBook("Alpha"), makeBook("Beta")]
        try insert(books, in: context)

        try CategoryStore.assign(tech, to: books, in: context)
        #expect(books[0].categories.count == 1)
        #expect(books[1].categories.count == 1)

        // Reassignment replaces the primary category instead of adding a second one.
        let fiction = try #require(try CategoryStore.ordered(in: context).first { $0.name == "Fiction" })
        try CategoryStore.assign(fiction, to: [books[0]], in: context)

        let reader = ModelContext(context.container)
        let stored = try reader.fetch(FetchDescriptor<Book>(sortBy: [SortDescriptor(\Book.title)]))
        #expect(stored.count == 2)
        #expect(stored[0].categories.map(\.name) == ["Fiction"])
        #expect(stored[1].categories.map(\.name) == ["Tech"])

        try CategoryStore.assign(nil, to: [books[1]], in: context)
        #expect(books[1].categories.isEmpty)
    }

    @Test func renamePersistsAndReorderNormalizesOrder() throws {
        let context = try makeContext()
        let tech = try CategoryStore.create("Tech", in: context)
        let history = try CategoryStore.create("History", in: context)
        let fiction = try CategoryStore.create("Fiction", in: context)

        try CategoryStore.move(fiction, by: -2, in: context)
        #expect(try CategoryStore.ordered(in: context).map(\.name) == ["Fiction", "History", "Tech"])

        try CategoryStore.rename(history, to: "  Non-fiction  ", in: context)
        #expect(history.name == "Non-fiction")

        let reader = ModelContext(context.container)
        let stored = try CategoryStore.ordered(in: reader)
        #expect(stored.map(\.name) == ["Fiction", "Non-fiction", "Tech"])
        #expect(stored.map(\.order) == [0, 1, 2])
        #expect(stored.contains { $0.persistentModelID == tech.persistentModelID })
    }

    @Test func emptyNameIsRejected() throws {
        let context = try makeContext()
        #expect(throws: CategoryStore.StoreError.self) {
            try CategoryStore.create("   ", in: context)
        }
        #expect(try CategoryStore.ordered(in: context).isEmpty)
    }

    @Test func deletingCategoryWithTwentyBooksKeepsEveryBook() throws {
        let context = try makeContext()
        let tech = try CategoryStore.create("Tech", in: context)
        let books = (1...20).map { makeBook("Book \($0)") }
        try insert(books, in: context)
        try CategoryStore.assign(tech, to: books, in: context)
        #expect(tech.books.count == 20)

        try CategoryStore.delete(tech, in: context)

        let reader = ModelContext(context.container)
        let storedBooks = try reader.fetch(FetchDescriptor<Book>(sortBy: [SortDescriptor(\Book.title)]))
        let storedCategories = try CategoryStore.ordered(in: reader)
        #expect(storedBooks.count == 20)
        #expect(storedCategories.isEmpty)
        #expect(storedBooks.allSatisfy { $0.categories.isEmpty })
        #expect(storedBooks.map(\.title) == (1...20).map { "Book \($0)" })
    }
}
