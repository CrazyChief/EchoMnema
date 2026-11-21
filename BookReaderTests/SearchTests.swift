import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Search")
struct SearchTests {
    private struct Library {
        let context: ModelContext
        let books: [Book]
        let tech: BookReader.Category
        let sciFi: BookReader.Tag

        func book(_ title: String) -> Book {
            books.first { $0.title == title }!
        }
    }

    private func makeLibrary() throws -> Library {
        let context = ModelContext(try ModelContainer.app(inMemory: true))

        let classics = BookReader.Category(name: "Класика", order: 0)
        let history = BookReader.Category(name: "History", order: 1)
        let tech = BookReader.Category(name: "Tech", order: 2)
        for category in [classics, history, tech] { context.insert(category) }

        let poetry = BookReader.Tag(name: "поезія")
        let memoir = BookReader.Tag(name: "memoir")
        let sciFi = BookReader.Tag(name: "sci-fi")
        for tag in [poetry, memoir, sciFi] { context.insert(tag) }

        let seeds: [(title: String, author: String, category: BookReader.Category, tags: [BookReader.Tag])] = [
            ("Кобзар", "Тарас Шевченко", classics, [poetry]),
            ("Café Society", "Anaïs Nin", history, [memoir]),
            ("Dune", "Frank Herbert", tech, [sciFi]),
            ("Вибране", "Володимир Зеленський", history, [])
        ]

        var books: [Book] = []
        for seed in seeds {
            let book = Book(
                title: seed.title,
                author: seed.author,
                format: "txt",
                sourcePath: "/tmp/\(UUID().uuidString)/source.txt",
                sourceLanguage: "uk"
            )
            context.insert(book)
            book.categories = [seed.category]
            book.tags = seed.tags
            books.append(book)
        }
        try context.save()

        return Library(context: context, books: books, tech: tech, sciFi: sciFi)
    }

    @Test func romanisedQueryFindsCyrillicAuthor() throws {
        let library = try makeLibrary()
        let index = LibrarySearchIndex(books: library.books)
        let kobzar = library.book("Кобзар")

        #expect(index.matches(kobzar, query: "shev"))
        #expect(index.matches(kobzar, query: "SHEV"))
        #expect(index.matches(kobzar, query: "Shevchenko"))
        #expect(index.matches(kobzar, query: "шев"))
    }

    @Test func romanisationMatchesZelenskyi() throws {
        let library = try makeLibrary()
        let index = LibrarySearchIndex(books: library.books)

        #expect(index.matches(library.book("Вибране"), query: "zelenskyi"))
        #expect(index.matches(library.book("Вибране"), query: "Zelenskyi"))
        #expect(index.matches(library.book("Вибране"), query: "Зеленський"))
    }

    @Test func diacriticsFoldOnBothSides() throws {
        let library = try makeLibrary()
        let index = LibrarySearchIndex(books: library.books)
        let cafe = library.book("Café Society")

        #expect(index.matches(cafe, query: "cafe"))
        #expect(index.matches(cafe, query: "CAFÉ"))
        #expect(index.matches(cafe, query: "anais"))
    }

    @Test func titleAuthorTagAndCategoryAreAllSearched() throws {
        let library = try makeLibrary()
        let index = LibrarySearchIndex(books: library.books)

        #expect(index.matches(library.book("Кобзар"), query: "kobzar"))
        #expect(index.matches(library.book("Кобзар"), query: "herbert") == false)
        #expect(index.matches(library.book("Dune"), query: "sci-fi"))
        #expect(index.matches(library.book("Dune"), query: "tech"))
        #expect(index.matches(library.book("Кобзар"), query: "класика"))
    }

    @Test func searchComposesWithFacets() throws {
        let library = try makeLibrary()
        let index = LibrarySearchIndex(books: library.books)

        var filters = FilterState()
        filters.category = .category(library.tech)
        filters.tags = [library.sciFi]
        filters.query = "dune"
        #expect(filters.apply(to: library.books, search: index).map(\.title) == ["Dune"])

        filters.query = "kobzar"
        #expect(filters.apply(to: library.books, search: index).isEmpty)

        filters.tags = []
        filters.query = "shev"
        #expect(filters.apply(to: library.books, search: index).isEmpty)
    }

    @Test func emptyQueryKeepsEveryBook() throws {
        let library = try makeLibrary()
        let index = LibrarySearchIndex(books: library.books)
        var filters = FilterState()
        filters.query = "   "

        #expect(filters.apply(to: library.books, search: index).count == library.books.count)
        #expect(index.matches(library.book("Dune"), query: ""))
    }

    @Test func debounceIsOneHundredFiftyMilliseconds() {
        #expect(LibrarySearch.debounce == .milliseconds(150))
    }

    @Test func sixtyBookIndexAbsorbsAKeystrokeBurst() throws {
        let context = ModelContext(try ModelContainer.app(inMemory: true))
        let category = BookReader.Category(name: "Класика", order: 0)
        let tag = BookReader.Tag(name: "поезія")
        context.insert(category)
        context.insert(tag)

        var books: [Book] = []
        for index in 0..<60 {
            let book = Book(
                title: "Книга \(index)",
                author: "Тарас Шевченко",
                format: "txt",
                sourcePath: "/tmp/\(UUID().uuidString)/source.txt",
                sourceLanguage: "uk"
            )
            context.insert(book)
            book.categories = [category]
            book.tags = [tag]
            books.append(book)
        }
        try context.save()

        let clock = ContinuousClock()
        let elapsed = clock.measure {
            let index = LibrarySearchIndex(books: books)
            for character in "shevchenko" {
                _ = index.matches(books[0], query: String(character))
            }
        }
        #expect(elapsed < .milliseconds(500))
    }
}
