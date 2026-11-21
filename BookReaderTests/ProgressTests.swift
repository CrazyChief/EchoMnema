import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Progress store")
struct ProgressTests {
    private struct Harness {
        let root: URL
        let storeURL: URL
        let container: ModelContainer
        let context: ModelContext
        let book: Book
    }

    private func makeHarness() throws -> Harness {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProgressTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let storeURL = root.appendingPathComponent("library.store")
        let container = try ModelContainer.app(url: storeURL)
        let context = ModelContext(container)

        let book = Book(title: "Resume", format: "txt", sourcePath: root.appendingPathComponent("source.txt").path, sourceLanguage: "en")
        book.chapters = [
            Chapter(index: 0, title: "One", sentenceIDs: (0..<4).map { "0:\($0)" }),
            Chapter(index: 1, title: "Two", sentenceIDs: (0..<5).map { "1:\($0)" }),
        ]
        context.insert(book)
        try context.save()

        return Harness(root: root, storeURL: storeURL, container: container, context: context, book: book)
    }

    /// A fresh container over the same file is what a relaunch gives the app.
    private func reload(_ harness: Harness) throws -> Book {
        let container = try ModelContainer.app(url: harness.storeURL)
        let context = ModelContext(container)
        return try #require(try context.fetch(FetchDescriptor<Book>()).first)
    }

    @Test func sentenceBoundaryThenBackgroundSurvivesRelaunch() throws {
        let harness = try makeHarness()
        let store = ProgressStore(context: harness.context, book: harness.book)

        store.record(SentenceID(bookID: harness.book.id, chapter: 1, index: 2), audioOffset: 0.4)
        store.record(SentenceID(bookID: harness.book.id, chapter: 1, index: 3))
        store.commit(audioOffset: 2.4) // pause mid-sentence
        store.commit(audioOffset: 2.4) // scenePhase == .background

        let reloaded = try reload(harness)
        let progress = try #require(reloaded.progress)
        #expect(progress.chapterIndex == 1)
        #expect(progress.sentenceIndex == 3)
        #expect(progress.audioSeconds == 2.4)

        let position = try #require(ReadingPosition(book: reloaded))
        #expect(position.chapterIndex == 1)
        #expect(position.sentenceIndex == 3)
        #expect(position.sentenceID == SentenceID(bookID: reloaded.id, chapter: 1, index: 3))
    }

    @Test func finishingTheLastSentenceSurvivesRelaunch() throws {
        let harness = try makeHarness()
        let store = ProgressStore(context: harness.context, book: harness.book)
        let last = SentenceID(bookID: harness.book.id, chapter: 1, index: 4)

        store.record(last)
        store.finish()

        let reloaded = try reload(harness)
        #expect(reloaded.progress?.finished == true)
        #expect(ProgressStore.fraction(for: reloaded) == 1)
        #expect(ReadingPosition(book: reloaded) == nil)
    }

    @Test func purgingTheAudioCacheLeavesProgressAlone() throws {
        let harness = try makeHarness()
        let cache = harness.root.appendingPathComponent("Audio", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        try Data(repeating: 0, count: 8).write(to: cache.appendingPathComponent("chapter-1.m4a"))

        let store = ProgressStore(context: harness.context, book: harness.book)
        store.record(SentenceID(bookID: harness.book.id, chapter: 0, index: 2))

        try FileManager.default.removeItem(at: cache)

        let reloaded = try reload(harness)
        #expect(reloaded.progress?.chapterIndex == 0)
        #expect(reloaded.progress?.sentenceIndex == 2)
    }

    @Test func startOverKeepsTheRowAtSentenceZero() throws {
        let harness = try makeHarness()
        let store = ProgressStore(context: harness.context, book: harness.book)
        store.record(SentenceID(bookID: harness.book.id, chapter: 1, index: 3))

        store.reset()

        let reloaded = try reload(harness)
        #expect(reloaded.progress?.chapterIndex == 0)
        #expect(reloaded.progress?.sentenceIndex == 0)
        #expect(reloaded.progress?.finished == false)
        #expect(ProgressStore.fraction(for: reloaded) == 0)
    }
}
