import Foundation
import SwiftUI

/// One folded haystack per book, built from a library snapshot. SwiftData
/// rehydrates `tags` and `categories` on access, so the haystack is built once
/// per fetch and typing only touches these strings.
struct LibrarySearchIndex {
    private var haystacks: [UUID: String] = [:]

    init(books: [Book] = []) {
        haystacks = Dictionary(
            books.map { book in
                let fields = [book.title, book.author ?? ""]
                    + book.tags.map(\.name)
                    + book.categories.map(\.name)
                return (book.id, LibrarySearch.normalise(fields.joined(separator: " ")))
            },
            uniquingKeysWith: { first, _ in first }
        )
    }

    /// `normalised` is the folded query. The caller debounces and folds once.
    func matches(_ book: Book, normalised: String) -> Bool {
        haystacks[book.id]?.contains(normalised) == true
    }

    func matches(_ book: Book, query: String) -> Bool {
        let needle = LibrarySearch.normalise(query)
        guard !needle.isEmpty else { return true }
        return matches(book, normalised: needle)
    }
}

enum LibrarySearch {
    /// Long enough to swallow a keystroke burst, short enough to feel live.
    static let debounce: Duration = .milliseconds(150)

    /// Case- and diacritic-insensitive folding plus Cyrillic → Latin
    /// transliteration. Folding alone keeps "café" and "cafe" together; the
    /// transliteration is what makes "shev" find "Шевченко" and "Zelenskyi"
    /// find "Зеленський".
    static func normalise(_ text: String) -> String {
        // Transliterate before folding: diacritic folding turns `й` into `и`,
        // which would lose the `i` in "Zelenskyi". Folding then handles Latin.
        var transliterated = ""
        transliterated.reserveCapacity(text.count)
        for character in text.lowercased() {
            if let latin = cyrillic[character] {
                transliterated.append(latin)
            } else if !apostrophes.contains(character) {
                transliterated.append(character)
            }
        }
        return transliterated.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: .current
        )
    }

    private static let apostrophes: Set<Character> = ["'", "’", "ʼ", "`"]

    /// Ukrainian and Russian letters, romanised the way readers type them.
    private static let cyrillic: [Character: String] = [
        "а": "a", "б": "b", "в": "v", "г": "h", "ґ": "g", "д": "d", "е": "e",
        "є": "ie", "ж": "zh", "з": "z", "и": "y", "і": "i", "ї": "i", "й": "i",
        "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r",
        "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts", "ч": "ch",
        "ш": "sh", "щ": "shch", "ь": "", "ю": "iu", "я": "ia",
        "ё": "e", "ы": "y", "э": "e", "ъ": ""
    ]
}

/// The native field keeps its own draft, so a keystroke redraws this bar only.
/// After `LibrarySearch.debounce` the draft lands in `FilterState.query` and
/// the grid renders once per pause instead of once per character.
///
/// The field is hosted by the navigation bar, so its anchor must be the screen
/// content — a zero-height anchor makes iOS 26+ draw the drawer at height 0.
struct LibrarySearchField<Content: View>: View {
    @Binding var query: String
    private let content: Content
    @State private var draft = ""

    init(query: Binding<String>, @ViewBuilder content: () -> Content) {
        self._query = query
        self.content = content()
    }

    var body: some View {
        content
            .flxSearch(
                text: $draft,
                prompt: "Search title, author, tag, or category",
                placement: .navigationBarDrawer(displayMode: .always)
            )
            .task(id: draft) {
                guard draft != query else { return }
                #if DEBUG
                // Benchmark control: isolates keystroke frames from the one
                // debounced grid update.
                if ProcessInfo.processInfo.environment["BOOKREADER_SEARCH_BENCH_NO_APPLY"] != nil {
                    return
                }
                #endif
                do {
                    try await Task.sleep(for: LibrarySearch.debounce)
                } catch {
                    return
                }
                query = draft
            }
            .onAppear { draft = query }
            .onChange(of: query) { _, value in
                // Clear, or any external reset, must empty the visible field.
                if value != draft { draft = value }
            }
            .task {
                #if DEBUG
                await runTypingBenchmarkIfNeeded()
                #endif
            }
    }

    #if DEBUG
    @State private var benchmarkStarted = false

    /// Physical-device typing check: one character per 80 ms, then a pause long
    /// enough for the debounce to land inside the measured window.
    private func runTypingBenchmarkIfNeeded() async {
        guard let text = ProcessInfo.processInfo.environment["BOOKREADER_SEARCH_BENCH"],
              !text.isEmpty,
              !benchmarkStarted else { return }
        benchmarkStarted = true

        try? await Task.sleep(for: .seconds(1))
        // The native search bar's first layout is not typing: warm it up so the
        // measured window is sustained input.
        draft = "x"
        try? await Task.sleep(for: .milliseconds(400))
        draft = ""
        try? await Task.sleep(for: .milliseconds(400))
        let meter = ScrollBenchmark(tag: "T022BENCH")
        meter.start()
        for character in text {
            guard !Task.isCancelled else { return }
            draft.append(character)
            try? await Task.sleep(for: .milliseconds(80))
        }
        try? await Task.sleep(for: .milliseconds(300))
        meter.finish()
        try? await Task.sleep(for: .seconds(2))
        exit(0)
    }
    #endif
}
