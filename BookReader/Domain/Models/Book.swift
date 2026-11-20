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
    var importedAt: Date
    var lastOpenedAt: Date?
    var wordCount: Int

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
        importedAt: Date = .now,
        lastOpenedAt: Date? = nil,
        wordCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.format = format
        self.sourcePath = sourcePath
        self.textPath = textPath
        self.coverPath = coverPath
        self.sourceLanguage = sourceLanguage
        self.importedAt = importedAt
        self.lastOpenedAt = lastOpenedAt
        self.wordCount = wordCount
    }
}

extension Book {
    /// iOS 17 SwiftData does not apply `.cascade` on `ModelContext.delete`, so remove owned rows first.
    func delete(from context: ModelContext) {
        for chapter in chapters { context.delete(chapter) }
        progress.map(context.delete)
        settings.map(context.delete)
        context.delete(self)
    }
}
