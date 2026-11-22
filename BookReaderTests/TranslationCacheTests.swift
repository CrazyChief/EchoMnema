import Foundation
import SwiftData
import Testing
@testable import BookReader

private actor CountingEngine: TranslationEngine {
    nonisolated static let engineID = "fake"
    nonisolated static let maxContextSentences = 3

    private(set) var calls = 0
    private(set) var contexts: [TranslationContext] = []
    private(set) var translated: [String] = []

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        calls += 1
        contexts.append(context)
        translated.append(contentsOf: sentences.map(\.text))
        return sentences.map { "t:\($0.text)" }
    }
}

@MainActor
@Suite("T043 translation cache")
struct TranslationCacheTests {
    nonisolated private static let bookID = UUID()

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TranslationCacheTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private var context: TranslationContext {
        TranslationContext(sourceLanguage: "uk", targetLanguage: "en")
    }

    private func sentences(_ count: Int, bookID: UUID = Self.bookID) -> [Sentence] {
        (0..<count).map {
            Sentence(
                id: SentenceID(bookID: bookID, chapter: 1, index: $0),
                text: "s\($0)"
            )
        }
    }

    private func id(_ index: Int, bookID: UUID = Self.bookID) -> SentenceID {
        SentenceID(bookID: bookID, chapter: 1, index: index)
    }

    private func key(
        _ text: String,
        promptHash: String,
        bookID: UUID = Self.bookID
    ) -> String {
        TranslationCache.key(
            text: text,
            engineID: CountingEngine.engineID,
            targetLanguage: "en",
            promptHash: promptHash
        )
    }

    @Test func putGetRoundTripsAcrossReloads() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let cacheKey = key("s0", promptHash: "p1")
        let first = TranslationCache(root: root)
        await first.put(cacheKey, text: "t:s0", bookID: Self.bookID, chapter: 1, promptHash: "p1")

        let reloaded = TranslationCache(root: root)
        #expect(await reloaded.get(cacheKey, bookID: Self.bookID) == "t:s0")
        #expect(await reloaded.get(cacheKey, bookID: UUID()) == nil)
        #expect(await reloaded.get(key("s0", promptHash: "p2"), bookID: Self.bookID) == nil)
        print("T043 reload hit=t:s0 other_book=nil other_prompt=nil")
    }

    @Test func secondPlaybackOfAChapterPerformsZeroEngineCalls() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let window = sentences(20)
        let first = CountingEngine()
        let firstPrefetcher = TranslationPrefetcher(
            engine: first,
            cache: TranslationCache(root: root)
        )
        await firstPrefetcher.start(window, at: id(0), context: context)
        for index in 0..<20 {
            _ = try await firstPrefetcher.awaitNext(id(index))
        }
        let firstCalls = await first.calls
        #expect(firstCalls == 20)

        // A relaunch: new engine, new prefetcher, cache read from disk.
        let second = CountingEngine()
        let secondPrefetcher = TranslationPrefetcher(
            engine: second,
            cache: TranslationCache(root: root)
        )
        await secondPrefetcher.start(window, at: id(0), context: context)
        for index in 0..<20 {
            #expect(try await secondPrefetcher.awaitNext(id(index)) == "t:s\(index)")
        }
        let secondCalls = await second.calls
        #expect(secondCalls == 0)
        print("T043 replay first_engine_calls=\(firstCalls) second_engine_calls=\(secondCalls)")
    }

    @Test func changingExtraPromptRetranslatesFromTheCursor() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let window = sentences(20)
        let firstPrefetcher = TranslationPrefetcher(
            engine: CountingEngine(),
            cache: TranslationCache(root: root)
        )
        await firstPrefetcher.start(window, at: id(0), context: context)
        for index in 0..<13 {
            _ = try await firstPrefetcher.awaitNext(id(index))
        }
        let oldHash = TranslationPrompt.promptHash(
            engineID: CountingEngine.engineID,
            context: context
        )

        var changed = context
        changed.extraPrompt = "Формальний тон, без скорочень."
        let engine = CountingEngine()
        let cache = TranslationCache(root: root)
        let prefetcher = TranslationPrefetcher(engine: engine, cache: cache)
        await prefetcher.start(window, at: id(5), context: changed)

        #expect(await prefetcher.promptChanged)
        #expect(await cache.get(key("s5", promptHash: oldHash), bookID: Self.bookID) == nil)
        #expect(try await prefetcher.awaitNext(id(5)) == "t:s5")
        let translated = await engine.translated
        #expect(translated.contains("s5"))
        print("T043 prompt_change warning=true re-translated=s5 old_entries=nil")
    }

    @Test func purgeRemovesTranslationsButNotBookTextOrProgress() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let bookID = Self.bookID
        let bookFolder = root.appendingPathComponent("Books/\(bookID.uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: bookFolder, withIntermediateDirectories: true)
        let textFile = bookFolder.appendingPathComponent("text.json")
        try Data("chapter text".utf8).write(to: textFile)

        let storeURL = root.appendingPathComponent("library.store")
        let container = try ModelContainer.app(url: storeURL)
        let modelContext = ModelContext(container)
        let book = Book(
            id: bookID,
            title: "Cached",
            format: "txt",
            sourcePath: bookFolder.appendingPathComponent("source.txt").path,
            sourceLanguage: "uk"
        )
        let progress = ReadingProgress(chapterIndex: 1, sentenceIndex: 7, audioSeconds: 1.5)
        modelContext.insert(progress)
        modelContext.insert(book)
        book.progress = progress
        try modelContext.save()

        let cache = TranslationCache(root: root.appendingPathComponent("Translations"))
        let cacheKey = key("s0", promptHash: "p1")
        await cache.put(cacheKey, text: "t:s0", bookID: bookID, chapter: 1, promptHash: "p1")
        #expect(await cache.get(cacheKey, bookID: bookID) == "t:s0")

        await cache.purge(bookID: bookID)

        #expect(await cache.get(cacheKey, bookID: bookID) == nil)
        #expect(FileManager.default.fileExists(atPath: textFile.path))

        let reloaded = try ModelContext(ModelContainer.app(url: storeURL))
            .fetch(FetchDescriptor<Book>()).first
        #expect(reloaded?.progress?.chapterIndex == 1)
        #expect(reloaded?.progress?.sentenceIndex == 7)
        #expect(reloaded?.progress?.audioSeconds == 1.5)
        print("T043 purge translations=nil book_text=kept progress=1/7")
    }

    @Test func chapterWindowEvictsTheLeastRecentlyUsedChapter() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let cache = TranslationCache(root: root, chapterWindow: 2)
        for chapter in 1...3 {
            await cache.put(
                key("s\(chapter)", promptHash: "p"),
                text: "t\(chapter)",
                bookID: Self.bookID,
                chapter: chapter,
                promptHash: "p"
            )
        }
        #expect(await cache.get(key("s1", promptHash: "p"), bookID: Self.bookID) == nil)
        #expect(await cache.get(key("s2", promptHash: "p"), bookID: Self.bookID) == "t2")
        #expect(await cache.get(key("s3", promptHash: "p"), bookID: Self.bookID) == "t3")

        // Re-reading chapter 1 makes it recent; chapter 2 is now the oldest.
        await cache.put(
            key("s1b", promptHash: "p"),
            text: "t1b",
            bookID: Self.bookID,
            chapter: 1,
            promptHash: "p"
        )
        #expect(await cache.get(key("s1b", promptHash: "p"), bookID: Self.bookID) == "t1b")
        #expect(await cache.get(key("s2", promptHash: "p"), bookID: Self.bookID) == nil)
        #expect(await cache.get(key("s3", promptHash: "p"), bookID: Self.bookID) == "t3")
        print("T043 window=2 chapters_kept=[1,3] evicted=2")
    }

    @Test func invalidateKeepsOnlyTheGivenPromptHash() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let cache = TranslationCache(root: root)
        await cache.put(key("s0", promptHash: "old"), text: "old", bookID: Self.bookID, chapter: 1, promptHash: "old")
        await cache.put(key("s1", promptHash: "new"), text: "new", bookID: Self.bookID, chapter: 1, promptHash: "new")

        let dropped = await cache.invalidate(promptHash: "new", bookID: Self.bookID)
        #expect(dropped == 1)
        #expect(await cache.get(key("s0", promptHash: "old"), bookID: Self.bookID) == nil)
        #expect(await cache.get(key("s1", promptHash: "new"), bookID: Self.bookID) == "new")
        print("T043 invalidate dropped=\(dropped) kept=new")
    }
}
