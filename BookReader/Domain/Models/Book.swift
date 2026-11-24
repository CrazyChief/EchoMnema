import Foundation
import SwiftData

@Model
final class Book {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String?
    var format: String
    var sourcePath: String
    var textPath: String?
    var coverPath: String?
    var sourceLanguage: String
    /// Raw `SourceEncoding` case name; `nil` means detect on every extraction.
    var encodingOverride: String?
    var importedAt: Date
    /// Bumped when metadata or the extracted cover changes; key for derived thumbnails.
    var updatedAt: Date = Date.now
    var lastOpenedAt: Date?
    var wordCount: Int
    /// Source pages; 0 for reflowable formats and books imported before T062.
    var pageCount: Int = 0

    @Relationship(deleteRule: .cascade)
    var chapters: [Chapter] = []

    @Relationship(deleteRule: .cascade)
    var progress: ReadingProgress?

    @Relationship(deleteRule: .cascade)
    var settings: BookSettings?

    @Relationship(inverse: \Category.books)
    var categories: [Category] = []

    @Relationship(inverse: \Tag.books)
    var tags: [Tag] = []

    init(
        id: UUID = UUID(),
        title: String,
        author: String? = nil,
        format: String,
        sourcePath: String,
        textPath: String? = nil,
        coverPath: String? = nil,
        sourceLanguage: String,
        encodingOverride: String? = nil,
        importedAt: Date = .now,
        updatedAt: Date = .now,
        lastOpenedAt: Date? = nil,
        wordCount: Int = 0,
        pageCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.format = format
        self.sourcePath = sourcePath
        self.textPath = textPath
        self.coverPath = coverPath
        self.sourceLanguage = sourceLanguage
        self.encodingOverride = encodingOverride
        self.importedAt = importedAt
        self.updatedAt = updatedAt
        self.lastOpenedAt = lastOpenedAt
        self.wordCount = wordCount
        self.pageCount = pageCount
    }
}

extension Book {
    /// iOS 17 SwiftData does not apply `.cascade` on `ModelContext.delete`, so remove owned rows first.
    /// The book folder holds source, extracted text, cover and future caches; all of it goes.
    func delete(from context: ModelContext) {
        let directory = URL(fileURLWithPath: sourcePath).deletingLastPathComponent()
        if directory.lastPathComponent == id.uuidString {
            try? FileManager.default.removeItem(at: directory)
        }
        for chapter in chapters { context.delete(chapter) }
        progress.map(context.delete)
        settings.map(context.delete)
        context.delete(self)
    }
}
