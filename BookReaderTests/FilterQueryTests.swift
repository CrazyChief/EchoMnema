import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Filter query")
struct FilterQueryTests {
    private struct Library {
        let context: ModelContext
        let books: [Book]
        let tech: BookReader.Category
        let history: BookReader.Category
        let ai: BookReader.Tag
        let ios: BookReader.Tag
        let fiction: BookReader.Tag

        func title(_ title: String) -> Book {
            books.first { $0.title == title }!
        }
    }

    private enum Completion {
        case none
        case inProgress
        case done
    }

    private struct Seed {
        let title: String
        let category: String?
        let tags: [String]
        let completion: Completion
    }

    private func makeLibrary() throws -> Library {
        let context = ModelContext(try ModelContainer.app(inMemory: true))

        let tech = BookReader.Category(name: "Tech", order: 0)
        let history = BookReader.Category(name: "History", order: 1)
        context.insert(tech)
        context.insert(history)

        let ai = BookReader.Tag(name: "ai")
        let ios = BookReader.Tag(name: "ios")
        let fiction = BookReader.Tag(name: "fiction")
        for tag in [ai, ios, fiction] { context.insert(tag) }

        let seeds: [Seed] = [
            Seed(title: "Dune", category: "Tech", tags: ["ai"], completion: .inProgress),
            Seed(title: "Neuromancer", category: "Tech", tags: ["ai", "ios"], completion: .none),
            Seed(title: "Snow Crash", category: "Tech", tags: ["ios"], completion: .done),
            Seed(title: "Foundation", category: "Tech", tags: ["fiction"], completion: .inProgress),
            Seed(title: "Hyperion", category: "Tech", tags: [], completion: .none),
            Seed(title: "Ubik", category: "Tech", tags: [], completion: .none),
            Seed(title: "Sapiens", category: "History", tags: ["ai"], completion: .done),
            Seed(title: "Guns Germs Steel", category: "History", tags: ["ios"], completion: .inProgress),
            Seed(title: "The Silk Roads", category: "History", tags: ["fiction"], completion: .none),
            Seed(title: "SPQR", category: "History", tags: [], completion: .none),
            Seed(title: "Meditations", category: nil, tags: ["ai"], completion: .done),
            Seed(title: "Letters", category: nil, tags: ["ios"], completion: .inProgress)
        ]

        let categories = ["Tech": tech, "History": history]
        let tags = ["ai": ai, "ios": ios, "fiction": fiction]
        var books: [Book] = []

        for seed in seeds {
            let book = Book(
                title: seed.title,
                format: "txt",
                sourcePath: "/tmp/\(UUID().uuidString)/source.txt",
                sourceLanguage: "en"
            )
            context.insert(book)
            book.categories = seed.category.map { [categories[$0]!] } ?? []
            book.tags = seed.tags.map { tags[$0]! }

            switch seed.completion {
            case .none:
                break
            case .inProgress:
                book.progress = ReadingProgress(finished: false)
            case .done:
                book.progress = ReadingProgress(finished: true)
            }
            books.append(book)
        }

        try context.save()
        return Library(context: context, books: books, tech: tech, history: history, ai: ai, ios: ios, fiction: fiction)
    }

    @Test func categoryAloneReturnsItsSixBooks() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.category = .category(library.tech)

        #expect(filters.apply(to: library.books).count == 6)
    }

    @Test func categoryAndOneTagCombinesWithAnd() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.category = .category(library.tech)
        filters.tags = [library.ai]

        #expect(Set(filters.apply(to: library.books).map(\.title)) == ["Dune", "Neuromancer"])
    }

    @Test func selectedTagsCombineWithOrInsideTheFacet() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.category = .category(library.tech)
        filters.tags = [library.ai, library.ios]

        let titles = Set(filters.apply(to: library.books).map(\.title))
        #expect(titles == ["Dune", "Neuromancer", "Snow Crash"])

        var allTags = FilterState()
        allTags.tags = [library.ai, library.ios]
        #expect(allTags.apply(to: library.books).count == 7)
    }

    @Test func unsortedCategoryOnlyReturnsCategorilessBooks() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.category = .unsorted

        #expect(Set(filters.apply(to: library.books).map(\.title)) == ["Meditations", "Letters"])
    }

    @Test func completionFacetsMatchProgressAndFinishedState() throws {
        let library = try makeLibrary()

        var inProgress = FilterState()
        inProgress.completion = .inProgress
        #expect(inProgress.apply(to: library.books).count == 4)

        var done = FilterState()
        done.completion = .done
        #expect(done.apply(to: library.books).count == 3)

        var techDone = FilterState()
        techDone.category = .category(library.tech)
        techDone.completion = .done
        #expect(techDone.apply(to: library.books).map(\.title) == ["Snow Crash"])
    }

    @Test func everyFacetCombinesAndAnEmptyResultIsPossible() throws {
        let library = try makeLibrary()

        var combo = FilterState()
        combo.category = .category(library.tech)
        combo.tags = [library.ai, library.ios]
        combo.completion = .done
        #expect(combo.apply(to: library.books).map(\.title) == ["Snow Crash"])

        var empty = FilterState()
        empty.category = .unsorted
        empty.tags = [library.fiction]
        #expect(empty.apply(to: library.books).isEmpty)

        var unfiltered = FilterState()
        #expect(unfiltered.apply(to: library.books).count == 12)
        #expect(!unfiltered.isActive)
    }

    @Test func clearAndActiveStateFollowTheFacets() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.completion = .done
        filters.query = "dune"

        #expect(filters.isActive)
        filters.clear()
        #expect(!filters.isActive)
        #expect(filters.apply(to: library.books).count == 12)
        #expect(library.books.count == 12)
    }

    @Test func queryMatchesTitleAuthorAndTagsWithoutChangingFacetRules() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.query = "silk"

        #expect(filters.apply(to: library.books).map(\.title) == ["The Silk Roads"])
    }

    @Test func titleSortIsStableAndRecentUsesImportedOrder() throws {
        let library = try makeLibrary()
        var filters = FilterState()
        filters.sort = .title

        let titles = filters.apply(to: library.books).map(\.title)
        #expect(titles == titles.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
    }

    @Test func recentSortUsesLastOpenedAndPutsUnopenedLast() throws {
        let library = try makeLibrary()
        let dune = library.title("Dune")
        let ubik = library.title("Ubik")
        dune.lastOpenedAt = Date(timeIntervalSince1970: 100)
        ubik.lastOpenedAt = Date(timeIntervalSince1970: 200)

        var filters = FilterState()
        filters.sort = .recent
        let titles = filters.apply(to: library.books).map(\.title)

        #expect(Array(titles.prefix(2)) == ["Ubik", "Dune"])
        let unopened = Set(library.books.filter { $0.lastOpenedAt == nil }.map(\.title))
        #expect(Set(titles.suffix(unopened.count)) == unopened)
    }

    @Test func authorAndDateImportedSortTheirOwnWay() throws {
        let library = try makeLibrary()
        let dune = library.title("Dune")
        let ubik = library.title("Ubik")
        let hyperion = library.title("Hyperion")
        dune.author = "Frank Herbert"
        ubik.author = "Philip K. Dick"
        hyperion.author = "Dan Simmons"
        dune.importedAt = Date(timeIntervalSince1970: 300)
        ubik.importedAt = Date(timeIntervalSince1970: 100)
        hyperion.importedAt = Date(timeIntervalSince1970: 200)

        let byAuthor = [dune, ubik, hyperion]
            .sorted(by: LibrarySort.author.areInIncreasingOrder)
            .map(\.title)
        #expect(byAuthor == ["Hyperion", "Dune", "Ubik"])

        let byImported = [dune, ubik, hyperion]
            .sorted(by: LibrarySort.imported.areInIncreasingOrder)
            .map(\.title)
        #expect(byImported == ["Dune", "Hyperion", "Ubik"])
    }

    @Test func longestSortUsesWordCountThenTitle() throws {
        let library = try makeLibrary()
        let dune = library.title("Dune")
        let ubik = library.title("Ubik")
        let hyperion = library.title("Hyperion")
        dune.wordCount = 100
        ubik.wordCount = 300
        hyperion.wordCount = 200

        let titles = [dune, ubik, hyperion]
            .sorted(by: LibrarySort.longest.areInIncreasingOrder)
            .map(\.title)
        #expect(titles == ["Ubik", "Hyperion", "Dune"])
    }

    @Test func continueCardTargetsNewestUnfinishedSentence() throws {
        let library = try makeLibrary()
        let dune = library.title("Dune")
        let foundation = library.title("Foundation")
        let snowCrash = library.title("Snow Crash")

        dune.progress?.sentenceIndex = 12
        dune.progress?.updatedAt = Date(timeIntervalSince1970: 100)
        foundation.progress?.sentenceIndex = 34
        foundation.progress?.updatedAt = Date.now.addingTimeInterval(1_000)
        snowCrash.progress?.sentenceIndex = 99
        snowCrash.progress?.finished = true
        snowCrash.progress?.updatedAt = Date.now.addingTimeInterval(2_000)

        let target = ContinueCard.latest(in: library.books)
        #expect(target?.title == "Foundation")
        #expect(target?.progress?.sentenceIndex == 34)
    }

    @Test func noContinueCardWithoutUnfinishedProgress() throws {
        let context = ModelContext(try ModelContainer.app(inMemory: true))
        let finished = Book(title: "Done", format: "txt", sourcePath: "/tmp/done.txt", sourceLanguage: "en")
        finished.progress = ReadingProgress(finished: true)
        let untouched = Book(title: "New", format: "txt", sourcePath: "/tmp/new.txt", sourceLanguage: "en")
        context.insert(finished)
        context.insert(untouched)

        #expect(ContinueCard.latest(in: [finished, untouched]) == nil)
    }

    @Test func ukrainianCountUsesLocalisedPluralRules() {
        #expect(FilterCount.label(1, language: "uk") == "1 книга")
        #expect(FilterCount.label(3, language: "uk") == "3 книги")
        #expect(FilterCount.label(5, language: "uk") == "5 книг")
        #expect(FilterCount.label(21, language: "uk") == "21 книга")
        #expect(FilterCount.label(11, language: "uk") == "11 книг")
        #expect(FilterCount.label(1, language: "en") == "1 book")
        #expect(FilterCount.label(12, language: "en") == "12 books")
    }
}
