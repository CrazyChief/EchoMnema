import SwiftData

extension ModelContainer {
    /// Every persisted entity. Audio and translation caches are files, not rows.
    static let appSchema = Schema([
        Book.self,
        Chapter.self,
        ReadingProgress.self,
        Category.self,
        Tag.self,
        BookSettings.self,
        CustomVoice.self,
        InstalledModel.self
    ])

    static func app(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: appSchema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: appSchema, configurations: configuration)
    }
}
