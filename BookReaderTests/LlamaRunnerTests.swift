import Foundation
import Testing
@testable import BookReader

@Suite("T040 llama runner")
struct LlamaRunnerTests {
    private let fourGigabytes: UInt64 = 4 * 1_073_741_824
    private let sixGigabytes: UInt64 = 6 * 1_073_741_824
    private let eightGigabytes: UInt64 = 8 * 1_073_741_824

    /// T046 measured 1 286 MB peak on the 6 GB iPhone 14, so 6 GB with a Piper
    /// narrator gets the 1.7B tier. Supertonic still keeps the two engines from
    /// being hot at once, and 4 GB stays on the small model.
    @Test func onePointSevenBillionTierNeedsSixGigabytesAndPiper() {
        #expect(
            LlamaTranslationEngine.recommendedModelID(
                deviceRAMBytes: sixGigabytes,
                activeTTSModelID: "piper-uk-medium"
            ) == "qwen3-1.7b-iq4xs"
        )
        #expect(
            LlamaTranslationEngine.recommendedModelID(
                deviceRAMBytes: sixGigabytes,
                activeTTSModelID: "supertonic-3"
            ) == "qwen3-0.6b"
        )
        #expect(
            LlamaTranslationEngine.recommendedModelID(
                deviceRAMBytes: fourGigabytes,
                activeTTSModelID: "piper-uk-medium"
            ) == "qwen3-0.6b"
        )
        #expect(
            LlamaTranslationEngine.recommendedModelID(
                deviceRAMBytes: eightGigabytes,
                activeTTSModelID: "piper-uk-medium"
            ) == "qwen3-1.7b-iq4xs"
        )
    }

    @Test func promptCarriesContextAndKeepsItOutOfTheAnswer() {
        let context = TranslationContext(
            sourceLanguage: "uk",
            targetLanguage: "en",
            previousSentences: ["Перше.", "Друге.", "Третє.", "Четверте."],
            chapterTitle: "Розділ 2",
            bookTitle: "Тіні забутих предків",
            bookAuthor: "Михайло Коцюбинський",
            glossary: ["ліс=forest"],
            extraPrompt: "Keep names unchanged."
        )

        let prompt = LlamaTranslationEngine.prompt(for: "Ліс мовчить.", context: context)

        #expect(prompt.contains("Ukrainian into English"))
        #expect(prompt.contains("Book: Тіні забутих предків"))
        #expect(prompt.contains("Author: Михайло Коцюбинський"))
        #expect(prompt.contains("Chapter: Розділ 2"))
        #expect(prompt.contains("- ліс → forest"))
        #expect(prompt.contains("Keep names unchanged."))
        #expect(prompt.contains("do not translate them"))
        #expect(prompt.contains("Ліс мовчить."))
        #expect(prompt.contains("Return only the translation"))
        #expect(!prompt.contains("- Перше."))
        #expect(prompt.contains("- Друге.") && prompt.contains("- Четверте."))
    }

    @Test func answerIsTheFirstLineWithoutPreambleEcho() {
        let source = "Ліс мовчить."

        #expect(
            LlamaTranslationEngine.parse(
                "assistant\nTranslation: The forest is silent.\nExtra note.",
                source: source
            ) == "The forest is silent."
        )
        #expect(
            LlamaTranslationEngine.parse("Ліс мовчить.\nThe forest is silent.", source: source)
                == "The forest is silent."
        )
        #expect(
            LlamaTranslationEngine.parse("1. The forest is silent.", source: source)
                == "The forest is silent."
        )
        #expect(
            LlamaTranslationEngine.parse("«The forest is silent.»\n", source: source)
                == "The forest is silent."
        )
        #expect(LlamaTranslationEngine.parse("\n  \n", source: source).isEmpty)
    }

    /// T046: Qwen3-1.7B answers a uk→en prompt with a bare `<think>` line and no
    /// closing tag; the app read that line aloud as the translation.
    @Test func bareThinkTagIsNotTheAnswer() {
        let source = "Ліс мовчить, і тільки вітер гойдає верхівки старих смерек."

        #expect(
            LlamaTranslationEngine.parse(
                "<think>\nThe forest is silent, and only the wind sways the tops of the old firs.",
                source: source
            ) == "The forest is silent, and only the wind sways the tops of the old firs."
        )
        #expect(
            LlamaTranslationEngine.parse(
                "Thinking\n\nThe forest is silent.",
                source: source
            ) == "The forest is silent."
        )
    }
}

#if !targetEnvironment(simulator)
@Suite("T040 llama runner on device")
struct LlamaRunnerDeviceTests {
    private let passage = [
        "Ліс мовчить, і тільки вітер гойдає верхівки старих смерек.",
        "Іван ішов стежкою, яка вела до річки.",
        "Він згадав, як батько вчив його слухати тишу.",
        "Над горами повільно пливли сиві хмари.",
        "Марічка чекала біля старої криниці.",
        "Її руки були холодні від ранкової води.",
        "Вони разом дивилися, як сонце піднімається над полониною.",
        "У селі ще спали, і дим із коминів стояв нерухомо.",
        "Птахи прокидалися в кущах і починали свою пісню.",
        "Іван розповів їй про далеку дорогу, яку бачив уві сні.",
        "Вона слухала мовчки, не перебиваючи його.",
        "Кожне слово падало в тишу, наче камінь у воду.",
        "Раптом із лісу долинув далекий звук трембіти.",
        "Марічка здригнулася і мимоволі взяла його за руку.",
        "Вони стояли так, доки звук не розчинився в повітрі.",
        "Сонце вже золотило верхівки дерев.",
        "Пора було повертатися до села.",
        "Дорога назад здавалася коротшою, ніж учора.",
        "Біля воріт їх зустрів старий пес.",
        "Так почався день, який вони запам'ятали назавжди."
    ]

    @Test(.timeLimit(.minutes(15)))
    func twentySentencePassageTranslatesAndUnloadReturnsMemory() async throws {
        let modelURL = try #require(
            LlamaTranslationEngine.installedModelPath(modelID: "qwen3-1.7b-iq4xs"),
            "Install qwen3-1.7b-iq4xs in Application Support/Models before running this test."
        )
        let manifestData = try #require(
            Bundle.main.url(forResource: "models", withExtension: "json"),
            "models.json is missing from the app bundle."
        )
        let manifest = try ModelManifest.decode(try Data(contentsOf: manifestData))
        let model = try #require(manifest.model(id: "qwen3-1.7b-iq4xs"))
        let installed = InstalledModel(
            id: model.id,
            kind: model.kind.rawValue,
            version: model.version,
            localPath: modelURL.deletingLastPathComponent().path,
            bytes: model.bytes,
            sha256: model.sha256,
            ramClassGB: model.ramClass
        )

        let engine = LlamaTranslationEngine(model: model, installed: installed)
        let report = try await engine.load()
        #expect(report.loadSeconds < 6)
        print("T040 device model=\(modelURL.path)")
        print("T040 device available_at_load=\(report.availableBytesAtLoad)")

        let context = TranslationContext(
            sourceLanguage: "uk",
            targetLanguage: "en",
            chapterTitle: "Розділ 1",
            bookTitle: "Тіні забутих предків"
        )

        // Streaming proof: the first sentence arrives token by token, long
        // before the generation finishes.
        let streamStarted = CFAbsoluteTimeGetCurrent()
        var firstToken: Double?
        var streamedTokens = 0
        var streamedRaw = ""
        let stream = try engine.stream(sentence: passage[0], context: context)
        for try await token in stream {
            if firstToken == nil {
                firstToken = CFAbsoluteTimeGetCurrent() - streamStarted
                print("T040 device first_token=\(String(format: "%.3f", firstToken!))s")
            }
            streamedTokens += 1
            streamedRaw += token
        }
        let streamElapsed = CFAbsoluteTimeGetCurrent() - streamStarted
        #expect(streamedTokens > 5)
        #expect(!LlamaTranslationEngine.parse(streamedRaw, source: passage[0]).isEmpty)

        let started = CFAbsoluteTimeGetCurrent()
        let sentences = passage.enumerated().map {
            Sentence(
                id: SentenceID(bookID: UUID(), chapter: 0, index: $0.offset),
                text: $0.element
            )
        }
        let translations = try await engine.translate(sentences, context: context)
        let elapsed = CFAbsoluteTimeGetCurrent() - started
        engine.unload()
        let afterUnload = engine.lastUnloadAvailableBytes ?? 0

        print("T040 device stream_elapsed=\(String(format: "%.1f", streamElapsed))s tokens=\(streamedTokens)")
        print("T040 device elapsed=\(String(format: "%.1f", elapsed))s")
        print("T040 device available_after_unload=\(afterUnload)")
        for (index, line) in translations.enumerated() {
            print("T040 device \(index + 1). \(line)")
        }

        #expect(translations.count == 20)
        #expect(translations.allSatisfy { !$0.isEmpty && !$0.contains("Ліс") })
        #expect(firstToken != nil)
        #expect((firstToken ?? streamElapsed) < streamElapsed - 0.25)
        #expect(afterUnload > report.availableBytesAtLoad)
    }
}
#endif
