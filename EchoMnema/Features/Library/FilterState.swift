import Foundation
import SwiftData

/// How far a book has been read. A book with no progress row is untouched, so
/// it belongs to neither "in progress" nor "done".
enum CompletionFilter: String, CaseIterable, Identifiable {
    case any
    case inProgress
    case done

    var id: String { rawValue }

    var label: String {
        switch self {
        case .any: "Any"
        case .inProgress: "In progress"
        case .done: "Done"
        }
    }

    func matches(_ book: Book) -> Bool {
        switch self {
        case .any: true
        case .inProgress: book.progress.map { !$0.finished } ?? false
        case .done: book.progress?.finished == true
        }
    }
}

/// Ordering for the filtered grid. Raw values are persisted, so they must stay stable.
enum LibrarySort: String, CaseIterable, Identifiable {
    case recent
    case title
    case author
    case imported
    case longest

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: "Recent"
        case .title: "Title"
        case .author: "Author"
        case .imported: "Date imported"
        case .longest: "Longest"
        }
    }

    func areInIncreasingOrder(_ lhs: Book, _ rhs: Book) -> Bool {
        switch self {
        case .recent:
            // Unopened books are not "recent"; they follow every opened book.
            switch (lhs.lastOpenedAt, rhs.lastOpenedAt) {
            case let (left?, right?):
                if left != right { return left > right }
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                break
            }
            return newestImportedFirst(lhs, rhs)

        case .title:
            return titleAscending(lhs, rhs) ?? newestImportedFirst(lhs, rhs)

        case .author:
            let left = lhs.author ?? ""
            let right = rhs.author ?? ""
            let order = left.localizedCaseInsensitiveCompare(right)
            if order != .orderedSame { return order == .orderedAscending }
            return titleAscending(lhs, rhs) ?? newestImportedFirst(lhs, rhs)

        case .imported:
            return newestImportedFirst(lhs, rhs)

        case .longest:
            if lhs.wordCount != rhs.wordCount { return lhs.wordCount > rhs.wordCount }
            return titleAscending(lhs, rhs) ?? newestImportedFirst(lhs, rhs)
        }
    }

    /// `nil` when the titles are equal, so callers choose their own tie-break.
    private func titleAscending(_ lhs: Book, _ rhs: Book) -> Bool? {
        switch lhs.title.localizedCaseInsensitiveCompare(rhs.title) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: nil
        }
    }

    private func newestImportedFirst(_ lhs: Book, _ rhs: Book) -> Bool {
        if lhs.importedAt != rhs.importedAt { return lhs.importedAt > rhs.importedAt }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }
}

/// One filter bar's state. Facets combine with AND; selected tags combine with
/// OR inside their facet. `CategoryFilter` carries Unsorted as a real state, so
/// "all" and "no category" can never be confused.
struct FilterState {
    var category: CategoryFilter = .all
    var tags: Set<Tag> = []
    var completion: CompletionFilter = .any
    var query: String = ""
    var sort: LibrarySort = .recent

    var isActive: Bool {
        category != .all || !tags.isEmpty || completion != .any || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Chips-only state. Clear belongs to the chip row; the search field has
    /// its own clear control, so a query alone must not toggle this.
    var hasFacets: Bool {
        category != .all || !tags.isEmpty || completion != .any
    }

    /// Sort is presentation, not a filter: Clear keeps the chosen order.
    mutating func clear() {
        category = .all
        tags = []
        completion = .any
        query = ""
    }

    func matches(_ book: Book, search: LibrarySearchIndex, query: String? = nil) -> Bool {
        let needle = (query ?? self.query).trimmingCharacters(in: .whitespacesAndNewlines)
        return matches(book, search: search, normalised: LibrarySearch.normalise(needle))
    }

    private func matches(_ book: Book, search: LibrarySearchIndex, normalised: String) -> Bool {
        guard category.matches(book) else { return false }
        if !tags.isEmpty, !book.tags.contains(where: tags.contains) { return false }
        guard completion.matches(book) else { return false }
        guard !normalised.isEmpty else { return true }
        return search.matches(book, normalised: normalised)
    }

    /// SwiftData's `#Predicate` handles to-many `contains` poorly on iOS 17;
    /// under 2000 books this in-memory pass is the trade the architecture assumes.
    /// `search` and `query` let the library reuse its cached snapshot and
    /// debounced text instead of rebuilding them on every keystroke.
    func apply(to books: [Book], search: LibrarySearchIndex? = nil, query: String? = nil) -> [Book] {
        let needle = (query ?? self.query).trimmingCharacters(in: .whitespacesAndNewlines)
        let normalised = LibrarySearch.normalise(needle)
        let search = search ?? LibrarySearchIndex(books: normalised.isEmpty ? [] : books)
        return books
            .filter { matches($0, search: search, normalised: normalised) }
            .sorted(by: sort.areInIncreasingOrder)
    }

    func count(in books: [Book]) -> Int {
        let normalised = LibrarySearch.normalise(
            query.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let search = LibrarySearchIndex(books: normalised.isEmpty ? [] : books)
        return books.reduce(0) { $0 + (matches($1, search: search, normalised: normalised) ? 1 : 0) }
    }
}

/// Localised result count. Ukrainian has three plural forms; English has two.
enum FilterCount {
    static func label(_ count: Int, language: String = currentLanguage) -> String {
        guard language == "uk" else {
            return count == 1 ? "1 book" : "\(count) books"
        }
        let mod10 = count % 10
        let mod100 = count % 100
        if mod10 == 1, mod100 != 11 { return "\(count) книга" }
        if (2...4).contains(mod10), !(12...14).contains(mod100) { return "\(count) книги" }
        return "\(count) книг"
    }

    static func showButtonTitle(_ count: Int, language: String = currentLanguage) -> String {
        language == "uk" ? "Показати \(label(count, language: language))" : "Show \(label(count, language: language))"
    }

    static var currentLanguage: String {
        // The app bundle ships English only, so `Locale.current` stays English
        // even when the device or app language is Ukrainian. Plurals follow the
        // user's preferred language instead.
        let preferred = Locale.preferredLanguages.first ?? "en"
        return Locale(identifier: preferred).language.languageCode?.identifier ?? "en"
    }
}
