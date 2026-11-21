import Foundation
import Network
import SwiftUI
import Testing
import Translation
import UIKit
@testable import BookReader

/// Engine double: no framework, no model, no network.
private final class FakeTranslationEngine: TranslationEngine {
    static let engineID = "fake"
    static let maxContextSentences = 3

    var delayNanoseconds: UInt64 = 0
    private(set) var lastContext: TranslationContext?

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        lastContext = context
        guard !sentences.isEmpty else { return [] }
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return sentences.map { "\(context.targetLanguage):\($0.text)" }
    }
}

@Suite("T039 translation engine contract")
struct TranslationContractTests {
    private func sentences(_ texts: [String]) -> [Sentence] {
        texts.enumerated().map {
            Sentence(
                id: SentenceID(bookID: UUID(), chapter: 2, index: $0.offset),
                text: $0.element
            )
        }
    }

    private var context: TranslationContext {
        TranslationContext(
            sourceLanguage: "uk",
            targetLanguage: "en",
            previousSentences: ["Попереднє речення."],
            chapterTitle: "Розділ 1",
            bookTitle: "Тіні забутих предків",
            glossary: ["ліс=forest"],
            extraPrompt: "Keep names unchanged."
        )
    }

    private func networkReachable() async -> Bool {
        let monitor = NWPathMonitor()
        monitor.start(queue: .global())
        try? await Task.sleep(nanoseconds: 1_000_000_000)
        let path = monitor.currentPath
        print("T039 path=\(path.status) wifi=\(path.usesInterfaceType(.wifi)) cellular=\(path.usesInterfaceType(.cellular))")
        monitor.cancel()

        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 5
        let session = URLSession(configuration: configuration)
        var request = URLRequest(
            url: URL(string: "https://captive.apple.com/hotspot-detect.html?t=\(UUID().uuidString)")!
        )
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        do {
            let (_, response) = try await session.data(for: request)
            return (response as? HTTPURLResponse)?.statusCode == 200
        } catch {
            return false
        }
    }

    @Test func batchOrderIsPreserved() async throws {
        let engine = FakeTranslationEngine()
        let input = sentences(["Перше.", "Друге.", "Третє."])

        let output = try await engine.translate(input, context: context)

        #expect(output == input.map { "en:" + $0.text })
        #expect(engine.lastContext == context)
    }

    @Test func emptyInputReturnsEmptyWithoutWork() async throws {
        let engine = FakeTranslationEngine()
        engine.delayNanoseconds = 5_000_000_000

        let output = try await engine.translate([], context: context)

        #expect(output.isEmpty)
    }

    @Test func cancellationPropagatesThroughTranslate() async throws {
        let engine = FakeTranslationEngine()
        engine.delayNanoseconds = 5_000_000_000

        let task = Task { try await engine.translate(sentences(["Повільно."]), context: context) }
        try await Task.sleep(nanoseconds: 20_000_000)
        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
    }

    @Test func contextLimitsAreDeclaredNotGuessed() {
        let fake = FakeTranslationEngine()
        #expect(FakeTranslationEngine.maxContextSentences == 3)
        #expect(TranslationContext(sourceLanguage: "uk", targetLanguage: "en").previousSentences.isEmpty)
        #expect(fake.lastContext == nil)
    }

    @Test func unsupportedPairCarriesARenderableError() {
        let error = TranslationEngineError.unsupportedPair(source: "uk", target: "ja")
        #expect(error.errorDescription == "This device cannot translate UK to JA.")
    }

    @Test @MainActor func appleEngineRefusesAnUnsupportedPair() async throws {
        guard #available(iOS 18.0, *) else { return }
        let engine = AppleTranslationEngine()
        do {
            _ = try await engine.translate(sentences(["Привіт."]), context: TranslationContext(
                sourceLanguage: "zz",
                targetLanguage: "en"
            ))
            Issue.record("an unsupported pair must throw")
        } catch let error as TranslationEngineError {
            #expect(error == .unsupportedPair(source: "zz", target: "en"))
        }
        #expect(AppleTranslationEngine.maxContextSentences == 0)
        #expect(!AppleTranslationEngine.supportsPrompt)
    }

    @Test @MainActor func appleEngineReturnsEmptyImmediatelyForNoSentences() async throws {
        guard #available(iOS 18.0, *) else { return }
        let engine = AppleTranslationEngine()
        let output = try await engine.translate([], context: context)
        #expect(output.isEmpty)
    }

    @Test @MainActor func appleEngineProbesTheUkrEngPairAtRuntime() async throws {
        guard #available(iOS 18.0, *) else { return }
        let status = await AppleTranslationEngine.availability(source: "uk", target: "en")
        print("T039 uk->en status=\(status)")
        let reverse = await AppleTranslationEngine.availability(source: "en", target: "uk")
        print("T039 en->uk status=\(reverse)")
        let control = await AppleTranslationEngine.availability(source: "en", target: "fr")
        print("T039 en->fr status=\(control)")
    }

    @Test @MainActor func appleEngineKeepsResponseOrderByClientIdentifier() async throws {
        guard #available(iOS 18.0, *) else { return }
        let responses = [
            TranslationSession.Response(
                sourceLanguage: Locale.Language(identifier: "uk"),
                targetLanguage: Locale.Language(identifier: "en"),
                sourceText: "Третє.",
                targetText: "Third.",
                clientIdentifier: "2"
            ),
            TranslationSession.Response(
                sourceLanguage: Locale.Language(identifier: "uk"),
                targetLanguage: Locale.Language(identifier: "en"),
                sourceText: "Перше.",
                targetText: "First.",
                clientIdentifier: "0"
            ),
            TranslationSession.Response(
                sourceLanguage: Locale.Language(identifier: "uk"),
                targetLanguage: Locale.Language(identifier: "en"),
                sourceText: "Друге.",
                targetText: "Second.",
                clientIdentifier: "1"
            ),
        ]

        // Same ordering path the engine uses after a batch session.
        let ordered = AppleTranslationEngine.orderedTexts(responses, count: 3)
        #expect(ordered == ["First.", "Second.", "Third."])
    }

    #if !targetEnvironment(simulator)
    /// Live device check: downloads the pair on first use (system-managed) and
    /// proves the engine returns real translations, not the source text.
    @Test @MainActor func appleEngineTranslatesUkrainianToEnglishOnDevice() async throws {
        guard #available(iOS 18.0, *) else { return }
        let engine = AppleTranslationEngine()
        engine.onDownloadProgress = { print("T039 download progress=\($0)") }
        let host = AppleTranslationLiveHost(engine: engine)
        defer { host.close() }

        let input = sentences(["Привіт, світе.", "Це перевірка перекладу.", "Ліс мовчить."])
        let status = await AppleTranslationEngine.availability(source: "uk", target: "en")
        print("T039 device uk->en status=\(status)")
        print("T039 network reachable=\(await networkReachable())")
        guard status != .unsupported else {
            print("T039 pair not supported on this device")
            return
        }

        let started = Date()
        let output = try await engine.translate(input, context: context)
        print("T039 device translated in \(Date().timeIntervalSince(started))s: \(output)")
        print("T039 device source: \(input.map(\.text))")

        #expect(output.count == input.count)
        #expect(output.allSatisfy { !$0.isEmpty })
        for (source, translated) in zip(input, output) {
            #expect(source.text != translated)
        }

        let backInput = ["The forest is silent.", "Hello, world."]
        let back = try await engine.translate(
            sentences(backInput),
            context: TranslationContext(sourceLanguage: "en", targetLanguage: "uk")
        )
        print("T039 device en->uk: \(back)")
        #expect(back.count == backInput.count)
        #expect(zip(backInput, back).allSatisfy { $0 != $1 && !$1.isEmpty })
    }
    #endif
}

#if !targetEnvironment(simulator)
@available(iOS 18.0, *)
@MainActor
private struct AppleTranslationLiveHostView: View {    @ObservedObject var engine: AppleTranslationEngine

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .appleTranslationHost(engine)
    }
}

@available(iOS 18.0, *)
@MainActor
private final class AppleTranslationLiveHost {
    private let window: UIWindow
    private let controller: UIHostingController<AppleTranslationLiveHostView>

    init(engine: AppleTranslationEngine) {
        controller = UIHostingController(rootView: AppleTranslationLiveHostView(engine: engine))
        window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.windowLevel = .alert + 1
        window.makeKeyAndVisible()
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }
}
#endif

