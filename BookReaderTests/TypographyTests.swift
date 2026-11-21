import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Reading typography")
struct TypographyTests {
    private struct Harness {
        let root: URL
        let storeURL: URL
    }

    private func makeHarness() throws -> Harness {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TypographyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return Harness(root: root, storeURL: root.appendingPathComponent("library.store"))
    }

    /// A fresh container over the same file is what a relaunch gives the app.
    private func reload(_ harness: Harness) throws -> [Book] {
        let container = try ModelContainer.app(url: harness.storeURL)
        return try ModelContext(container).fetch(FetchDescriptor<Book>())
    }

    @Test func perBookTypographySurvivesRelaunch() throws {
        let harness = try makeHarness()
        let container = try ModelContainer.app(url: harness.storeURL)
        let context = ModelContext(container)

        let book = Book(title: "Persistence", format: "txt", sourcePath: "/tmp/persistence.txt", sourceLanguage: "en")
        book.settings = BookSettings(readingSize: 24, readingLineHeight: 1.8, readingFont: "sans")
        context.insert(book)
        try context.save()

        let stored = try #require(try reload(harness).first?.settings)
        #expect(stored.readingSize == 24)
        #expect(stored.readingLineHeight == 1.8)
        #expect(stored.readingFont == "sans")
    }

    @Test func booksKeepTheirOwnTypography() throws {
        let harness = try makeHarness()
        let container = try ModelContainer.app(url: harness.storeURL)
        let context = ModelContext(container)

        let small = Book(title: "Small", format: "txt", sourcePath: "/tmp/small.txt", sourceLanguage: "en")
        small.settings = BookSettings(readingSize: 16, readingLineHeight: 1.3, readingFont: "serif")
        let large = Book(title: "Large", format: "txt", sourcePath: "/tmp/large.txt", sourceLanguage: "en")
        large.settings = BookSettings(readingSize: 26, readingLineHeight: 1.9, readingFont: "sans")
        context.insert(small)
        context.insert(large)
        try context.save()

        let smallBook = try #require(try reload(harness).first { $0.title == "Small" })
        let largeBook = try #require(try reload(harness).first { $0.title == "Large" })
        #expect(smallBook.settings?.readingSize == 16)
        #expect(largeBook.settings?.readingSize == 26)
        #expect(smallBook.settings?.readingFont == "serif")
        #expect(largeBook.settings?.readingFont == "sans")
    }

    @Test func lineSpacingFollowsTheChosenLineHeight() {
        #expect(FLXReading.lineSpacing(for: 20, lineHeight: 1.5) == 10)
        #expect(abs(FLXReading.lineSpacing(for: 20) - 11) < 0.0001)
        #expect(FLXReading.minSize == 16)
        #expect(FLXReading.maxSize == 26)
        #expect(FLXReading.minLineHeight == 1.3)
        #expect(FLXReading.maxLineHeight == 1.9)
    }
}
