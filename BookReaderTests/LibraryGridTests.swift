import Foundation
import SwiftData
import Testing
import UIKit
@testable import BookReader

@Suite("Library grid")
struct LibraryGridTests {
    private func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000
            + Double(duration.components.attoseconds) / 1_000_000_000_000_000
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("LibraryGridTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeLargeCover(at url: URL) throws {
        let size = CGSize(width: 2_400, height: 3_600)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: size.height * 0.66, width: size.width, height: size.height * 0.34))
        }
        let data = try #require(image.jpegData(compressionQuality: 0.9))
        try data.write(to: url)
    }

    @Test func placeholderIsStableAndInEmeraldCharcoalRange() {
        let first = CoverPlaceholder.hue(for: "The Great Gatsby")
        let second = CoverPlaceholder.hue(for: "The Great Gatsby")
        #expect(first == second)
        #expect((0.35...0.50).contains(first))
        #expect(CoverPlaceholder.hue(for: "Дюна") != first)
        #expect(CoverPlaceholder.initials(for: "The Great Gatsby") == "TG")
        #expect(CoverPlaceholder.initials(for: "Дюна") == "Д")
    }

    @Test func thumbnailsAreDownsampledAndCached() async throws {
        let root = try temporaryDirectory()
        let cover = root.appendingPathComponent("cover.jpg")
        try makeLargeCover(at: cover)

        let id = UUID()
        let updatedAt = Date()
        let start = ContinuousClock.now
        let first = await ThumbnailCache.shared.thumbnail(
            for: id,
            coverPath: cover.path,
            updatedAt: updatedAt,
            maxPixelSize: 600
        )
        let firstDuration = start.duration(to: .now)

        let image = try #require(first)
        #expect(max(image.size.width, image.size.height) <= 600)
        #expect(milliseconds(firstDuration) < 150)
        print("T017 thumbnail first decode: \(milliseconds(firstDuration)) ms")

        let secondStart = ContinuousClock.now
        let second = await ThumbnailCache.shared.thumbnail(
            for: id,
            coverPath: cover.path,
            updatedAt: updatedAt,
            maxPixelSize: 600
        )
        let secondDuration = secondStart.duration(to: .now)

        #expect(second === image)
        #expect(milliseconds(secondDuration) < 20)
        print("T017 thumbnail cached read: \(milliseconds(secondDuration)) ms")

        // A new asset version must not reuse the old bitmap.
        let refreshed = await ThumbnailCache.shared.thumbnail(
            for: id,
            coverPath: cover.path,
            updatedAt: updatedAt.addingTimeInterval(60),
            maxPixelSize: 600
        )
        #expect(refreshed != nil)
        #expect(refreshed !== image)
    }

    @Test func progressRingUsesSentencePositionAcrossChapters() throws {
        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        let book = Book(title: "Progress", format: "txt", sourcePath: "/tmp/progress/source.txt", sourceLanguage: "en")
        book.chapters = (0..<3).map { index in
            Chapter(index: index, sentenceIDs: Array(repeating: "\(index):0", count: 10))
        }
        book.progress = ReadingProgress(chapterIndex: 1, sentenceIndex: 5)
        context.insert(book)
        try context.save()

        #expect(abs(BookTile.progressFraction(for: book) - 0.5) < 0.0001)

        book.progress?.sentenceIndex = 99
        #expect(abs(BookTile.progressFraction(for: book) - 20.0 / 30.0) < 0.0001)

        book.progress?.finished = true
        #expect(BookTile.progressFraction(for: book) == 1)
    }

    @Test func deletingBookRemovesRowAndFiles() throws {
        let root = try temporaryDirectory()
        let id = UUID()
        let bookDirectory = root.appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: bookDirectory, withIntermediateDirectories: true)
        let source = bookDirectory.appendingPathComponent("source.txt")
        try "text".write(to: source, atomically: true, encoding: .utf8)
        try "cover".write(to: bookDirectory.appendingPathComponent("cover.jpg"), atomically: true, encoding: .utf8)
        try "{}".write(to: bookDirectory.appendingPathComponent("text.json"), atomically: true, encoding: .utf8)

        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        let book = Book(id: id, title: "Delete me", format: "txt", sourcePath: source.path, sourceLanguage: "en")
        context.insert(book)
        try context.save()

        book.delete(from: context)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<Book>()) == 0)
        #expect(!FileManager.default.fileExists(atPath: bookDirectory.path))
    }

    @Test func deletingBookLeavesAnUnrelatedDirectoryAlone() throws {
        let root = try temporaryDirectory()
        let unrelated = root.appendingPathComponent("OtherBook", isDirectory: true)
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)
        let source = unrelated.appendingPathComponent("source.txt")
        try "text".write(to: source, atomically: true, encoding: .utf8)

        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        let book = Book(title: "Wrong path", format: "txt", sourcePath: source.path, sourceLanguage: "en")
        context.insert(book)
        try context.save()

        book.delete(from: context)
        try context.save()

        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }
}
