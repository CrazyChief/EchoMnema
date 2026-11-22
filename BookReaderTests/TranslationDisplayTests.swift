import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("T044 translation display")
struct TranslationDisplayTests {
    private func makeStoreURL() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TranslationDisplayTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root.appendingPathComponent("library.store")
    }

    @Test func displayModePersistsPerBook() throws {
        let storeURL = try makeStoreURL()
        let container = try ModelContainer.app(url: storeURL)
        let context = ModelContext(container)

        let translated = Book(title: "Translated", format: "txt", sourcePath: "/tmp/a.txt", sourceLanguage: "uk")
        translated.settings = BookSettings(translationDisplayMode: TranslationDisplayMode.translated.rawValue)
        let original = Book(title: "Original", format: "txt", sourcePath: "/tmp/b.txt", sourceLanguage: "uk")
        original.settings = BookSettings(translationDisplayMode: TranslationDisplayMode.original.rawValue)
        context.insert(translated)
        context.insert(original)
        try context.save()

        // A fresh container over the same file is what a relaunch gives the app.
        let reloaded = try ModelContext(try ModelContainer.app(url: storeURL)).fetch(FetchDescriptor<Book>())
        #expect(reloaded.first { $0.title == "Translated" }?.settings?.translationDisplayMode == "translated")
        #expect(reloaded.first { $0.title == "Original" }?.settings?.translationDisplayMode == "original")
        #expect(TranslationDisplayMode.stored(nil) == .interleaved)
    }

    @Test func targetLanguagesAreLimitedByTheNarrationModel() {
        // Supertonic speaks both languages; Piper models speak one.
        #expect(TranslationTargets.available(sourceLanguage: "uk", ttsModelID: "supertonic-3") == ["en"])
        #expect(TranslationTargets.available(sourceLanguage: "en", ttsModelID: "supertonic-3") == ["uk"])
        #expect(TranslationTargets.available(sourceLanguage: "uk", ttsModelID: "piper-en-medium") == ["en"])
        #expect(TranslationTargets.available(sourceLanguage: "en", ttsModelID: "piper-uk-medium") == ["uk"])
        // A Ukrainian-only voice cannot speak English, so there is no target.
        #expect(TranslationTargets.available(sourceLanguage: "uk", ttsModelID: "piper-uk-medium").isEmpty)
    }

    @Test func promptSupportIsNamedForTheActiveEngine() {
        #expect(!TranslationEngineSupport.supportsPrompt("apple"))
        #expect(TranslationEngineSupport.supportsPrompt("qwen3-1.7b-iq4xs"))
        #expect(!TranslationEngineSupport.supportsPrompt(nil))
        #expect(TranslationEngineSupport.isEnabled("apple"))
        #expect(!TranslationEngineSupport.isEnabled("off"))
    }
}
