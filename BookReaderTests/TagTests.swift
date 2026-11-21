import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Tags")
struct TagTests {
    private func makeContext() throws -> ModelContext {
        ModelContext(try ModelContainer.app(inMemory: true))
    }

    private func makeBook(_ title: String) -> Book {
        Book(
            title: title,
            format: "txt",
            sourcePath: "/tmp/\(UUID().uuidString)/source.txt",
            sourceLanguage: "en"
        )
    }

    @Test func sciFiAndLowercaseSciFiResolveToOneTag() throws {
        let context = try makeContext()
        let first = try TagStore.resolve("Sci-Fi", in: context)
        let second = try TagStore.resolve("sci-fi", in: context)
        try context.save()

        #expect(first === second)
        #expect(first.name == "Sci-Fi")
        #expect(first.nameKey == "sci-fi")
        #expect(try context.fetchCount(FetchDescriptor<BookReader.Tag>()) == 1)
    }

    @Test func surroundingAndRepeatedWhitespaceCollapses() throws {
        let context = try makeContext()
        let tag = try TagStore.resolve("  Hard   Science  ", in: context)

        #expect(tag.name == "Hard Science")
        #expect(tag.nameKey == "hard science")
    }

    @Test func assigningTheSameTagTwiceIsIdempotent() throws {
        let context = try makeContext()
        let book = makeBook("Dune")
        context.insert(book)

        try TagStore.assign(["Sci-Fi"], to: book, in: context)
        try TagStore.assign(["sci-fi"], to: book, in: context)

        #expect(book.tags.count == 1)
        #expect(book.tags.first?.name == "Sci-Fi")
        #expect(try context.fetchCount(FetchDescriptor<BookReader.Tag>()) == 1)
    }

    @Test func duplicateNamesInOneAssignmentCollapse() throws {
        let context = try makeContext()
        let book = makeBook("Dune")
        context.insert(book)

        try TagStore.assign(["Sci-Fi", " sci-fi ", "SCI-FI"], to: book, in: context)

        #expect(book.tags.map(\.name) == ["Sci-Fi"])
    }

    @Test func bookKeepsItsTagSetAcrossContexts() throws {
        let container = try ModelContainer.app(inMemory: true)
        let writer = ModelContext(container)
        let book = makeBook("Dune")
        writer.insert(book)
        let names = ["Sci-Fi", "Favourite", "Award Winner"]

        try TagStore.assign(names, to: book, in: writer)

        let reader = ModelContext(container)
        let stored = try #require(try reader.fetch(FetchDescriptor<Book>()).first)
        #expect(stored.tags.count == names.count)
        #expect(Set(stored.tags.map(\.name)) == Set(names))
    }

    @Test func typingSciSuggestsSciFiAndHidesSelectedTags() throws {
        let context = try makeContext()
        for name in ["Sci-Fi", "Science", "Fantasy"] {
            _ = try TagStore.resolve(name, in: context)
        }
        try context.save()

        let tags = try context.fetch(FetchDescriptor<BookReader.Tag>())
        let sciFi = try #require(tags.first { $0.name == "Sci-Fi" })

        #expect(Set(TagStore.suggestions(for: "sci", among: tags).map(\.name)) == ["Sci-Fi", "Science"])
        #expect(TagStore.suggestions(for: "SCI", among: tags, excluding: [sciFi]).map(\.name) == ["Science"])
        #expect(TagStore.suggestions(for: "", among: tags).isEmpty)
    }

    @Test func metadataDraftSavesTagsWithTheSameNormalisation() throws {
        let context = try makeContext()
        let book = makeBook("Dune")
        context.insert(book)
        let draft = BookMetadataDraft(
            title: "Dune",
            author: "",
            language: "en",
            encoding: .auto,
            tags: ["Sci-Fi", "sci-fi"]
        )

        try BookMetadata.apply(draft, document: nil, to: book, in: context)

        #expect(book.tags.map(\.name) == ["Sci-Fi"])
        #expect(try context.fetchCount(FetchDescriptor<BookReader.Tag>()) == 1)
    }

    @Test func clearingABooksTagsKeepsTheTagRow() throws {        let context = try makeContext()
        let book = makeBook("Dune")
        context.insert(book)

        try TagStore.assign(["Sci-Fi"], to: book, in: context)
        try TagStore.assign([], to: book, in: context)

        #expect(book.tags.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<BookReader.Tag>()) == 1)
    }
}
