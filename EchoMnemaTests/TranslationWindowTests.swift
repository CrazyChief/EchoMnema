import Foundation
import Testing
@testable import EchoMnema

/// Prompt-capable engine, so one engine call carries one sentence like Qwen3.
private actor WindowEngine: TranslationEngine {
    nonisolated static let engineID = "window"
    nonisolated static let maxContextSentences = 3

    private(set) var calls: [[String]] = []

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        calls.append(sentences.map(\.text))
        return sentences.map { "t:\($0.text)" }
    }

    var callCount: Int { calls.count }
    var translated: [String] { calls.flatMap { $0 } }
}

/// Holds the first call until the test releases it, so a leave can be observed
/// while the window is genuinely in flight.
private actor GatedWindowEngine: TranslationEngine {
    nonisolated static let engineID = "gated-window"
    nonisolated static let maxContextSentences = 3

    private(set) var calls = 0
    private var gate: CheckedContinuation<Void, Never>?
    private var released = false

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        calls += 1
        if !released {
            await withCheckedContinuation { gate = $0 }
        }
        return sentences.map { "t:\($0.text)" }
    }

    func release() {
        released = true
        gate?.resume()
        gate = nil
    }

    func waitForCall() async {
        while calls == 0 { await Task.yield() }
    }
}

@Suite("T058 translation window")
struct TranslationWindowTests {
    private static let bookID = UUID()

    private var context: TranslationContext {
        TranslationContext(sourceLanguage: "uk", targetLanguage: "en")
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TranslationWindowTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func makeSentences(_ count: Int) -> [Sentence] {
        (0..<count).map {
            Sentence(
                id: SentenceID(bookID: Self.bookID, chapter: 1, index: $0),
                text: "s\($0)"
            )
        }
    }

    private func id(_ index: Int) -> SentenceID {
        SentenceID(bookID: Self.bookID, chapter: 1, index: index)
    }

    private func makePrefetcher(
        engine: TranslationEngine,
        cache: TranslationCache?
    ) -> TranslationPrefetcher {
        TranslationPrefetcher(
            engine: engine,
            cache: cache,
            lookahead: TranslationPrefetcher.displayWindowAhead
        )
    }

    private func fillWindow(
        _ prefetcher: TranslationPrefetcher,
        _ sentences: [Sentence],
        from cursor: Int
    ) async throws {
        for offset in 0..<(TranslationPrefetcher.displayWindowAhead + 1) {
            let sentence = sentences[cursor + offset]
            let text = offset == 0
                ? try await prefetcher.awaitNext(sentence.id)
                : try await prefetcher.awaitWindow(sentence.id)
            #expect(text == "t:\(sentence.text)")
        }
    }

    @Test func openingTranslatesOnlyCurrentPlusTwo() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = WindowEngine()
        let sentences = makeSentences(300)

        let prefetcher = makePrefetcher(engine: engine, cache: TranslationCache(root: root))
        await prefetcher.start(sentences, at: id(0), context: context)
        try await fillWindow(prefetcher, sentences, from: 0)
        try await Task.sleep(for: .milliseconds(100))

        let calls = await engine.callCount
        let translated = await engine.translated
        #expect(calls == 3)
        #expect(translated == ["s0", "s1", "s2"])
        print("T058 open chapter_sentences=300 window=3 engine_calls=\(calls)")
    }

    @Test func advancingTenSentencesTranslatesTenWindowsAndNoSweep() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = WindowEngine()
        let cache = TranslationCache(root: root)
        let sentences = makeSentences(300)

        // Opening, then ten cursor advances. Each advance re-arms the same
        // current + 2 window the reader arms; the cache serves the overlap.
        for cursor in 0...10 {
            let prefetcher = makePrefetcher(engine: engine, cache: cache)
            await prefetcher.start(sentences, at: id(cursor), context: context)
            try await fillWindow(prefetcher, sentences, from: cursor)
        }
        try await Task.sleep(for: .milliseconds(100))

        let calls = await engine.callCount
        let translated = await engine.translated
        #expect(calls == 13)
        #expect(Set(translated) == Set((0...12).map { "s\($0)" }))
        print("T058 advance windows=10 engine_calls=\(calls) translated=\(translated.count) sweep=false")
    }

    @Test func leavingMidWindowCancelsWithoutLanding() async throws {
        let engine = GatedWindowEngine()
        let sentences = makeSentences(20)

        let prefetcher = makePrefetcher(engine: engine, cache: nil)
        await prefetcher.start(sentences, at: id(0), context: context)
        let window = Task {
            for index in 0..<3 {
                _ = try await prefetcher.awaitNext(id(index))
            }
        }
        await engine.waitForCall()

        await prefetcher.cancel()
        do {
            try await window.value
            Issue.record("the cancelled window must not complete")
        } catch {
            #expect(error is CancellationError)
        }
        await engine.release()
        try await Task.sleep(for: .milliseconds(100))

        #expect(await prefetcher.translation(for: id(0)) == nil)
        #expect(await engine.calls == 1)
        print("T058 cancel in_flight=1 waiter_resumed=true stored_after_cancel=nil")
    }

    @Test func reopeningTheChapterServesTheWindowFromCache() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let sentences = makeSentences(20)

        let first = WindowEngine()
        let firstPrefetcher = makePrefetcher(engine: first, cache: TranslationCache(root: root))
        await firstPrefetcher.start(sentences, at: id(0), context: context)
        try await fillWindow(firstPrefetcher, sentences, from: 0)
        #expect(await first.callCount == 3)

        // Re-opening: a fresh engine and cache actor read the files back.
        let second = WindowEngine()
        let secondPrefetcher = makePrefetcher(engine: second, cache: TranslationCache(root: root))
        await secondPrefetcher.start(sentences, at: id(0), context: context)
        try await fillWindow(secondPrefetcher, sentences, from: 0)
        let calls = await second.callCount
        #expect(calls == 0)
        print("T058 reopen first_calls=3 second_calls=\(calls)")
    }

    @Test func promptChangeRepopulatesOnlyTheWindow() async throws {
        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let cache = TranslationCache(root: root)
        let sentences = makeSentences(200)

        let first = WindowEngine()
        let firstPrefetcher = makePrefetcher(engine: first, cache: cache)
        await firstPrefetcher.start(sentences, at: id(0), context: context)
        try await fillWindow(firstPrefetcher, sentences, from: 0)

        let oldHash = TranslationPrompt.promptHash(engineID: WindowEngine.engineID, context: context)
        let oldKey = TranslationCache.key(
            text: "s0",
            engineID: WindowEngine.engineID,
            targetLanguage: context.targetLanguage,
            promptHash: oldHash
        )
        #expect(await cache.get(oldKey, bookID: Self.bookID) == "t:s0")

        var styled = context
        styled.extraPrompt = "Formal register"
        let second = WindowEngine()
        let secondPrefetcher = makePrefetcher(engine: second, cache: cache)
        await secondPrefetcher.start(sentences, at: id(0), context: styled)
        #expect(await secondPrefetcher.promptChanged)
        try await fillWindow(secondPrefetcher, sentences, from: 0)
        try await Task.sleep(for: .milliseconds(100))

        #expect(await cache.get(oldKey, bookID: Self.bookID) == nil)
        #expect(await second.callCount == 3)
        #expect(await second.translated == ["s0", "s1", "s2"])
        print("T058 prompt old_cache=nil rebuilt_window=3 engine_calls=3")
    }

    /// The reported book: 380+ pages across many outline chapters, so a chapter-wide
    /// loop would translate far beyond the window.
    @Test(.enabled(if: TestFixtures.hasBooks)) func pdfOpeningTranslatesOnlyTheWindow() async throws {
        let pdf = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("debug/books/48 законів влади.pdf")
        guard FileManager.default.fileExists(atPath: pdf.path) else {
            print("T058 pdf missing=skip path=\(pdf.path)")
            return
        }

        let data = try Data(contentsOf: pdf)
        let document = try await Task.detached(priority: .userInitiated) {
            try PdfImporter.parse(data: data, bookID: Self.bookID, fallbackTitle: "48 законів влади")
        }.value
        let sentences = document.chapters.flatMap { $0.paragraphs.flatMap(\.sentences) }
        #expect(document.chapters.count > 1)
        #expect(sentences.count > 1_000)

        let root = try makeRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let engine = WindowEngine()
        let cache = TranslationCache(root: root)

        let prefetcher = makePrefetcher(engine: engine, cache: cache)
        await prefetcher.start(sentences, at: sentences[0].id, context: context)
        try await fillWindow(prefetcher, sentences, from: 0)
        try await Task.sleep(for: .milliseconds(100))
        let openingCalls = await engine.callCount
        #expect(openingCalls == 3)

        // Ten cursor advances on the real document, each re-arming the window.
        for cursor in 1...10 {
            let next = makePrefetcher(engine: engine, cache: cache)
            await next.start(sentences, at: sentences[cursor].id, context: context)
            try await fillWindow(next, sentences, from: cursor)
        }
        try await Task.sleep(for: .milliseconds(100))
        let totalCalls = await engine.callCount
        let translated = await engine.translated
        #expect(totalCalls - openingCalls == 10)
        #expect(translated.count == 13)

        print(
            "T058 pdf pages=\(document.chapters[0].paragraphs.count) "
                + "sentences=\(sentences.count) chapters=\(document.chapters.count) "
                + "open_calls=\(openingCalls) advance_10_calls=\(totalCalls - openingCalls) "
                + "total_calls=\(totalCalls) sweep=false"
        )
    }
}
