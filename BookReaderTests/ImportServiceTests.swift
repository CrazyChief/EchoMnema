import Foundation
import SwiftData
import Testing
@testable import BookReader

@Suite("ImportService")
struct ImportServiceTests {
    private final class BundleToken {}

    private struct Harness {
        let container: ModelContainer
        let root: URL
        let library: URL
        let service: ImportService
        let inbox: URL
    }

    private func makeHarness() throws -> Harness {
        let container = try ModelContainer.app(inMemory: true)
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImportServiceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let library = root.appendingPathComponent("Books", isDirectory: true)
        return Harness(
            container: container,
            root: root,
            library: library,
            service: ImportService(container: container, rootDirectory: library),
            inbox: root.appendingPathComponent("Inbox", isDirectory: true)
        )
    }

    private func fixture(_ name: String, _ ext: String, in folder: String) throws -> URL {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: name, withExtension: ext, subdirectory: "Fixtures/\(folder)")
            ?? bundle.url(forResource: name, withExtension: ext)
        return try #require(url)
    }

    /// The picker hands over a URL outside the sandbox; copying into the temp inbox
    /// reproduces that shape without relying on security scope.
    private func stage(_ fixture: URL, in inbox: URL, as name: String? = nil) throws -> URL {
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let destination = inbox.appendingPathComponent(name ?? fixture.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: fixture, to: destination)
        return destination
    }

    private func collect(_ stream: AsyncStream<ImportUpdate>) async -> [ImportUpdate] {
        var updates: [ImportUpdate] = []
        for await update in stream { updates.append(update) }
        return updates
    }

    private func books(in container: ModelContainer) throws -> [Book] {
        try ModelContext(container).fetch(FetchDescriptor<Book>())
    }

    private func folders(in root: URL) throws -> [URL] {
        guard FileManager.default.fileExists(atPath: root.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey]
        ).filter { try $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true }
    }

    @Test func importsAllFourFormats() async throws {
        let harness = try makeHarness()
        let urls = [
            try stage(try fixture("uk-novel", "txt", in: "txt"), in: harness.inbox),
            try stage(try fixture("epub3", "epub", in: "epub"), in: harness.inbox),
            try stage(try fixture("utf8", "fb2", in: "fb2"), in: harness.inbox),
            try stage(try fixture("text", "pdf", in: "pdf"), in: harness.inbox),
        ]

        let updates = await collect(harness.service.importBooks(from: urls))

        #expect(updates.filter { $0.phase == .failed }.isEmpty)
        #expect(updates.filter { $0.phase == .finished }.count == 4)
        #expect(Set(updates.filter { $0.phase == .finished }.compactMap(\.bookID)).count == 4)
        for events in Dictionary(grouping: updates, by: \.fileName).values {
            #expect(events.map(\.phase) == [.copying, .parsing, .finished])
        }

        let imported = try books(in: harness.container)
        #expect(imported.count == 4)
        #expect(Set(imported.map(\.format)) == ["txt", "epub", "fb2", "pdf"])
        #expect(imported.allSatisfy { $0.title.isEmpty == false })
        #expect(imported.allSatisfy { $0.wordCount > 0 })

        for book in imported {
            let textURL = try #require(book.textPath.map(URL.init(fileURLWithPath:)))
            #expect(FileManager.default.fileExists(atPath: textURL.path))
            let document = try JSONDecoder().decode(BookDocument.self, from: Data(contentsOf: textURL))
            #expect(document.totalSentences > 0)
            #expect(FileManager.default.fileExists(atPath: book.sourcePath))
            #expect(book.sourcePath.contains("/\(book.id.uuidString)/source."))
        }

        let epub = try #require(imported.first { $0.format == "epub" })
        #expect(epub.coverPath != nil)
        #expect(FileManager.default.fileExists(atPath: try #require(epub.coverPath)))
    }

    @Test func importingTheSameFileTwiceReturnsTheExistingBook() async throws {
        let harness = try makeHarness()
        let url = try stage(try fixture("uk-novel", "txt", in: "txt"), in: harness.inbox)

        let first = await collect(harness.service.importBooks(from: [url]))
        let second = await collect(harness.service.importBooks(from: [url]))

        let firstID = try #require(first.first { $0.phase == .finished }?.bookID)
        let secondID = try #require(second.first { $0.phase == .finished }?.bookID)
        #expect(first.first { $0.phase == .finished }?.isDuplicate == false)
        #expect(second.first { $0.phase == .finished }?.isDuplicate == true)
        #expect(secondID == firstID)
        #expect(try books(in: harness.container).count == 1)
        #expect(try folders(in: harness.library).count == 1)
    }

    @Test func reimportingTheSameFileKeepsSavedProgress() async throws {
        let harness = try makeHarness()
        let url = try stage(try fixture("uk-novel", "txt", in: "txt"), in: harness.inbox)

        _ = await collect(harness.service.importBooks(from: [url]))
        let context = ModelContext(harness.container)
        let book = try #require(try context.fetch(FetchDescriptor<Book>()).first)
        book.progress = ReadingProgress(chapterIndex: 0, sentenceIndex: 3, audioSeconds: 0.4)
        try context.save()
        let bookID = book.id

        let second = await collect(harness.service.importBooks(from: [url]))

        let finished = try #require(second.first { $0.phase == .finished })
        #expect(finished.isDuplicate == true)
        #expect(finished.bookID == bookID)
        let reloaded = try #require(try ModelContext(harness.container).fetch(FetchDescriptor<Book>()).first)
        #expect(reloaded.progress?.chapterIndex == 0)
        #expect(reloaded.progress?.sentenceIndex == 3)
        #expect(reloaded.progress?.audioSeconds == 0.4)
    }

    @Test func corruptFileLeavesNoRowAndNoFolder() async throws {
        let harness = try makeHarness()
        let broken = harness.inbox.appendingPathComponent("broken.epub")
        try FileManager.default.createDirectory(at: harness.inbox, withIntermediateDirectories: true)
        try Data("this is not a zip archive".utf8).write(to: broken)

        let updates = await collect(harness.service.importBooks(from: [broken]))

        let failure = try #require(updates.last)
        #expect(failure.phase == .failed)
        #expect(failure.fileName == "broken.epub")
        #expect((failure.message?.isEmpty ?? true) == false)
        #expect(failure.message?.contains("ZIPFoundation") == false)
        #expect(failure.message?.contains("operation couldn") == false)
        #expect(try books(in: harness.container).isEmpty)
        #expect(try folders(in: harness.library).isEmpty)
    }

    @Test func batchKeepsGoodFileAndReportsTheBadOneByName() async throws {
        let harness = try makeHarness()
        let good = try stage(try fixture("uk-novel", "txt", in: "txt"), in: harness.inbox)
        let bad = harness.inbox.appendingPathComponent("truncated.epub")
        try Data("PK".utf8).write(to: bad)

        let updates = await collect(harness.service.importBooks(from: [good, bad]))

        #expect(updates.filter { $0.phase == .finished }.count == 1)
        let failure = try #require(updates.last { $0.phase == .failed })
        #expect(failure.fileName == "truncated.epub")
        #expect(try books(in: harness.container).count == 1)
        #expect(try folders(in: harness.library).count == 1)
    }
}
