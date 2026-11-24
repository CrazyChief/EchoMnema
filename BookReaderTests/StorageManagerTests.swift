import AVFoundation
import Foundation
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Storage manager")
struct StorageManagerTests {
    private func makeRoot() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("StorageManagerTests-\(UUID().uuidString)", isDirectory: true)
    }

    private func write(_ bytes: Int, to url: URL, modified: Date? = nil) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(count: bytes).write(to: url)
        if let modified {
            try FileManager.default.setAttributes(
                [.modificationDate: modified],
                ofItemAtPath: url.path
            )
        }
    }

    private func allocatedBytes(of url: URL) throws -> Int64 {
        let values = try url.resourceValues(
            forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        )
        return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
    }

    @Test func reportSplitsCachesByCategoryAndBook() throws {
        let root = makeRoot()
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let translations = root.appendingPathComponent("Translations", isDirectory: true)
        let models = root.appendingPathComponent("Models", isDirectory: true)
        let first = UUID()
        let second = UUID()
        let third = UUID()

        try write(120_000, to: audio.appendingPathComponent("\(first.uuidString)/a.wav"))
        try write(40_000, to: audio.appendingPathComponent("\(first.uuidString)/b.wav"))
        try write(60_000, to: audio.appendingPathComponent("\(second.uuidString)/c.wav"))
        try write(30_000, to: translations.appendingPathComponent("\(first.uuidString)/t.txt"))
        try write(10_000, to: translations.appendingPathComponent("\(third.uuidString)/t.txt"))
        try write(90_000, to: models.appendingPathComponent("supertonic-3/v1/model.onnx"))

        let manager = StorageManager(
            audioRoot: audio,
            translationRoot: translations,
            modelRoot: models
        )
        let report = manager.report()

        #expect(report.usage.audioBytes == StorageManager.allocatedBytes(in: audio))
        #expect(report.usage.translationBytes == StorageManager.allocatedBytes(in: translations))
        #expect(report.usage.modelBytes == StorageManager.allocatedBytes(in: models))
        #expect(report.usage.totalBytes == report.usage.audioBytes
            + report.usage.translationBytes + report.usage.modelBytes)

        let firstUsage = try #require(report.books.first { $0.bookID == first })
        let secondUsage = try #require(report.books.first { $0.bookID == second })
        let thirdUsage = try #require(report.books.first { $0.bookID == third })
        #expect(firstUsage.audioBytes == StorageManager.allocatedBytes(
            in: audio.appendingPathComponent(first.uuidString, isDirectory: true)
        ))
        #expect(firstUsage.translationBytes == StorageManager.allocatedBytes(
            in: translations.appendingPathComponent(first.uuidString, isDirectory: true)
        ))
        #expect(secondUsage.audioBytes > 0)
        #expect(secondUsage.translationBytes == 0)
        #expect(thirdUsage.audioBytes == 0)
        #expect(thirdUsage.translationBytes > 0)
        #expect(report.books.map(\.totalBytes) == report.books.map(\.totalBytes).sorted(by: >))
    }

    @Test func audioCapEvictsOldestFirst() throws {
        let root = makeRoot()
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let bookID = UUID()
        let oldest = audio.appendingPathComponent("\(bookID.uuidString)/oldest.wav")
        let middle = audio.appendingPathComponent("\(bookID.uuidString)/middle.wav")
        let newest = audio.appendingPathComponent("\(bookID.uuidString)/newest.wav")
        let base = Date(timeIntervalSince1970: 1_000)
        try write(100_000, to: oldest, modified: base)
        try write(100_000, to: middle, modified: base.addingTimeInterval(60))
        try write(100_000, to: newest, modified: base.addingTimeInterval(120))
        let cap = try allocatedBytes(of: newest)

        let manager = StorageManager(
            audioRoot: audio,
            translationRoot: root.appendingPathComponent("Translations"),
            modelRoot: root.appendingPathComponent("Models")
        )
        let removed = manager.enforceAudioCap(limitBytes: cap)

        #expect(removed == 2)
        #expect(!FileManager.default.fileExists(atPath: oldest.path))
        #expect(!FileManager.default.fileExists(atPath: middle.path))
        #expect(FileManager.default.fileExists(atPath: newest.path))
        #expect(manager.report().usage.audioBytes <= cap)
    }

    @Test func perBookPurgesLeaveOtherCachesBooksAndProgress() throws {
        let root = makeRoot()
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let translations = root.appendingPathComponent("Translations", isDirectory: true)
        let models = root.appendingPathComponent("Models", isDirectory: true)
        let first = UUID()
        let second = UUID()
        let bookText = root.appendingPathComponent("Books/\(first.uuidString)/text.json")
        try write(10_000, to: audio.appendingPathComponent("\(first.uuidString)/a.wav"))
        try write(10_000, to: audio.appendingPathComponent("\(second.uuidString)/b.wav"))
        try write(10_000, to: translations.appendingPathComponent("\(first.uuidString)/t.txt"))
        try write(10_000, to: translations.appendingPathComponent("\(second.uuidString)/t.txt"))
        try write(10_000, to: models.appendingPathComponent("supertonic-3/v1/model.onnx"))
        try write(10_000, to: bookText)

        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        context.insert(ReadingProgress(chapterIndex: 2, sentenceIndex: 5, audioSeconds: 1.5))
        try context.save()

        let manager = StorageManager(
            audioRoot: audio,
            translationRoot: translations,
            modelRoot: models
        )
        manager.purgeAudio(bookID: first)
        #expect(!FileManager.default.fileExists(
            atPath: audio.appendingPathComponent(first.uuidString).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: audio.appendingPathComponent(second.uuidString).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: translations.appendingPathComponent(first.uuidString).path
        ))

        manager.purgeTranslations(bookID: second)
        #expect(!FileManager.default.fileExists(
            atPath: translations.appendingPathComponent(second.uuidString).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: translations.appendingPathComponent(first.uuidString).path
        ))
        #expect(FileManager.default.fileExists(atPath: bookText.path))
        #expect(try context.fetch(FetchDescriptor<ReadingProgress>()).count == 1)
    }

    @Test func purgingAudioWhilePlayingKeepsTheCurrentSentenceInMemory() async throws {
        let bookID = UUID()
        let document = makeDocument(bookID: bookID, sentenceCount: 8)
        let root = makeRoot()
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let cache = AudioCache(root: audio)
        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(engine: engine, cache: cache),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )
        let manager = StorageManager(
            audioRoot: audio,
            translationRoot: root.appendingPathComponent("Translations"),
            modelRoot: root.appendingPathComponent("Models")
        )

        coordinator.play()
        await waitUntil { graph.scheduledSentenceCount == 2 }
        let cachedBeforePurge = await cache.totalBytes
        #expect(cachedBeforePurge > 0)

        manager.purgeAudio()
        #expect(!FileManager.default.fileExists(atPath: audio.path))

        var rendered = 0
        while coordinator.cursor != nil, rendered < 600 {
            try graph.renderOffline(frames: 2_400) { _ in }
            rendered += 1
            try await Task.sleep(for: .milliseconds(1))
        }
        let cachedAfterPlayback = await cache.totalBytes
        #expect(coordinator.cursor == nil, "playback finished after the purge")
        #expect(cachedAfterPlayback > 0, "later sentences were synthesised again")
    }

    /// Accelerated equivalent of a 6-hour listening session: the fake engine's
    /// WAV is 88 200 B/s, so six hours writes ~1.9 GB of unique sentences, well
    /// past the 500 MB production cap. Opt in with TEST_RUNNER_T052_STRESS=1.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["T052_STRESS"] == "1"))
    func sixHourListeningVolumeStaysUnderOneGigabyte() throws {
        let root = makeRoot()
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let translations = root.appendingPathComponent("Translations", isDirectory: true)
        let bookID = UUID()
        defer { try? FileManager.default.removeItem(at: root) }

        let bytesPerSecond: Int64 = 88_200 // 44 100 Hz · mono · 16-bit PCM
        let sessionBytes = 6 * 3_600 * bytesPerSecond
        let chunkBytes = 8 << 20
        let chunk = Data(count: chunkBytes)
        let chapter = audio.appendingPathComponent(bookID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: chapter, withIntermediateDirectories: true)

        var written: Int64 = 0
        var index = 0
        while written < sessionBytes {
            let url = chapter.appendingPathComponent(String(format: "%04d.wav", index))
            FileManager.default.createFile(atPath: url.path, contents: nil)
            let handle = try FileHandle(forWritingTo: url)
            try handle.write(contentsOf: chunk.prefix(Int(min(Int64(chunkBytes), sessionBytes - written))))
            try handle.close()
            try FileManager.default.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_000 + Double(index) * 60)],
                ofItemAtPath: url.path
            )
            written += Int64(min(chunkBytes, Int(sessionBytes - written)))
            index += 1
        }
        // A small translation cache rides along, as it would after six hours.
        try write(10_000_000, to: translations.appendingPathComponent("\(bookID.uuidString)/t.txt"))

        let manager = StorageManager(
            audioRoot: audio,
            translationRoot: translations,
            modelRoot: root.appendingPathComponent("Models")
        )
        let before = manager.report().usage
        #expect(before.audioBytes > StorageManager.audioLimitBytes)

        let removed = manager.enforceAudioCap()
        let after = manager.report().usage

        #expect(removed > 0)
        #expect(after.audioBytes <= StorageManager.audioLimitBytes)
        #expect(after.totalBytes < 1_000_000_000)
        #expect(!FileManager.default.fileExists(
            atPath: chapter.appendingPathComponent("0000.wav").path
        ))
        #expect(FileManager.default.fileExists(
            atPath: chapter.appendingPathComponent(String(format: "%04d.wav", index - 1)).path
        ))
        print("T052_STRESS before=\(before.audioBytes) after=\(after.audioBytes) "
            + "total=\(after.totalBytes) removed=\(removed) files=\(index)")
    }

    @Test func purgeAllCachesLeavesBooksAndProgress() throws {
        let root = makeRoot()
        let audio = root.appendingPathComponent("Audio", isDirectory: true)
        let translations = root.appendingPathComponent("Translations", isDirectory: true)
        let models = root.appendingPathComponent("Models", isDirectory: true)
        let bookText = root.appendingPathComponent("Books/\(UUID().uuidString)/text.json")
        try write(10_000, to: audio.appendingPathComponent("\(UUID().uuidString)/a.wav"))
        try write(10_000, to: translations.appendingPathComponent("\(UUID().uuidString)/t.txt"))
        try write(10_000, to: models.appendingPathComponent("supertonic-3/v1/model.onnx"))
        try write(10_000, to: bookText)

        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        context.insert(ReadingProgress(chapterIndex: 4, sentenceIndex: 9))
        try context.save()

        let manager = StorageManager(
            audioRoot: audio,
            translationRoot: translations,
            modelRoot: models
        )
        manager.purgeAllCaches()

        #expect(!FileManager.default.fileExists(atPath: audio.path))
        #expect(!FileManager.default.fileExists(atPath: translations.path))
        #expect(!FileManager.default.fileExists(atPath: models.path))
        #expect(FileManager.default.fileExists(atPath: bookText.path))
        #expect(manager.report() == .init(usage: .init(), books: []))
        let progress = try context.fetch(FetchDescriptor<ReadingProgress>())
        #expect(progress.count == 1)
        #expect(progress.first?.sentenceIndex == 9)
    }

    private func makeDocument(bookID: UUID, sentenceCount: Int) -> BookDocument {
        BookDocument(chapters: [
            BookDocument.Chapter(
                index: 0,
                title: "Chapter 1",
                paragraphs: [
                    Paragraph(sentences: (0..<sentenceCount).map { index in
                        Sentence(
                            id: SentenceID(bookID: bookID, chapter: 0, index: index),
                            text: "sentence \(index) " + String(repeating: "a", count: 20)
                        )
                    })
                ]
            )
        ])
    }

    private func waitUntil(
        timeout: TimeInterval = 5,
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }
}
