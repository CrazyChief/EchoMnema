import Foundation
import Testing
@testable import BookReader

@Suite("T041 translation prompt")
struct TranslationPromptTests {
    private func context(
        source: String = "uk",
        target: String = "en",
        previous: [String] = [],
        chapter: String? = nil,
        book: String? = nil,
        author: String? = nil,
        glossary: [String] = [],
        extra: String? = nil
    ) -> TranslationContext {
        TranslationContext(
            sourceLanguage: source,
            targetLanguage: target,
            previousSentences: previous,
            chapterTitle: chapter,
            bookTitle: book,
            bookAuthor: author,
            glossary: glossary,
            extraPrompt: extra
        )
    }

    @Test func fullContextMatchesGoldenPrompt() {
        let prompt = TranslationPrompt(
            sentence: "Ліс мовчить.",
            context: context(
                previous: ["Перше речення.", "Друге речення.", "Третє речення."],
                chapter: "Розділ 1",
                book: "Тіні забутих предків",
                author: "Михайло Коцюбинський",
                glossary: ["ліс=forest", "тиша=silence"],
                extra: "Зберігай імена персонажів без змін."
            )
        )

        #expect(prompt.text == """
        <|im_start|>system
        You are a precise literary translator. Translate Ukrainian into English.
        <|im_end|>
        <|im_start|>user
        Book: Тіні забутих предків
        Author: Михайло Коцюбинський
        Chapter: Розділ 1
        Previous source sentences, for context only — do not translate them:
        - Перше речення.
        - Друге речення.
        - Третє речення.
        Glossary (source → target):
        - ліс → forest
        - тиша → silence
        Style note: Зберігай імена персонажів без змін.
        Sentence to translate:
        Ліс мовчить.
        Return only the translation of the sentence above. Do not translate the context, do not add notes, quotation marks, numbering, or the source text.
        /no_think
        <|im_end|>
        <|im_start|>assistant

        """)
    }

    @Test func minimalContextMatchesGoldenPrompt() {
        let prompt = TranslationPrompt.build(
            context: context(source: "en", target: "uk"),
            sentence: "Hello."
        )

        #expect(prompt == """
        <|im_start|>system
        You are a precise literary translator. Translate English into Ukrainian.
        <|im_end|>
        <|im_start|>user
        Sentence to translate:
        Hello.
        Return only the translation of the sentence above. Do not translate the context, do not add notes, quotation marks, numbering, or the source text.
        /no_think
        <|im_end|>
        <|im_start|>assistant

        """)
    }

    @Test func oldestSentencesAreDroppedToStayInsideTheBudget() {
        let oldest = "OLDEST " + String(repeating: "слово ", count: 200)
        let middle = "MIDDLE " + String(repeating: "слово ", count: 200)
        let newest = "NEWEST " + String(repeating: "слово ", count: 200)
        let prompt = TranslationPrompt(
            sentence: "Ліс мовчить.",
            context: context(
                previous: [oldest, middle, newest],
                extra: "NEVER DROP THE EXTRA PROMPT"
            )
        )

        print(
            "T041 trimmed_tokens=\(prompt.estimatedTokens) budget=\(TranslationPrompt.tokenBudget) "
                + "kept=\(prompt.includedPreviousSentences.count)"
        )
        #expect(prompt.estimatedTokens <= TranslationPrompt.tokenBudget)
        #expect(!prompt.text.contains("OLDEST"))
        #expect(!prompt.text.contains("MIDDLE"))
        #expect(prompt.text.contains("NEWEST"))
        #expect(prompt.text.contains("NEVER DROP THE EXTRA PROMPT"))
    }

    @Test func aTypicalThreeSentenceContextFitsTheBudget() {
        let prompt = TranslationPrompt(
            sentence: "Ліс мовчить, і тільки вітер гойдає верхівки старих смерек.",
            context: context(
                previous: [
                    "Іван ішов стежкою, яка вела до річки.",
                    "Він згадав, як батько вчив його слухати тишу.",
                    "Над горами повільно пливли сиві хмари."
                ],
                book: "Тіні забутих предків",
                author: "Михайло Коцюбинський",
                glossary: ["ліс=forest"]
            )
        )

        print(
            "T041 typical_tokens=\(prompt.estimatedTokens) budget=\(TranslationPrompt.tokenBudget) "
                + "context=\(prompt.includedPreviousSentences.count)"
        )
        #expect(prompt.estimatedTokens <= TranslationPrompt.tokenBudget)
    }

    @Test func extraPromptSurvivesEveryTrim() {
        let long = String(repeating: "слово ", count: 300)
        let prompt = TranslationPrompt(
            sentence: "Ліс мовчить.",
            context: context(previous: [long, long, long], extra: "keep this instruction")
        )

        #expect(prompt.text.contains("Style note: keep this instruction"))
        #expect(prompt.text.contains("keep this instruction"))
    }

    @Test func promptHashTracksTheSkeletonNotTheSentence() {
        let base = context(glossary: ["ліс=forest"], extra: "Keep names.")
        let same = context(glossary: ["ліс=forest"], extra: "Keep names.")
        let changed = TranslationPrompt.promptHash(
            engineID: "qwen3",
            context: context(glossary: ["ліс=forest"], extra: "Keep places.")
        )
        print(
            "T041 hash_base=\(TranslationPrompt.promptHash(engineID: "qwen3", context: base)) "
                + "hash_changed=\(changed)"
        )
        #expect(TranslationPrompt.promptHash(engineID: "qwen3", context: base).count == 64)
        #expect(changed.count == 64)

        #expect(
            TranslationPrompt.promptHash(engineID: "qwen3", context: base)
                == TranslationPrompt.promptHash(engineID: "qwen3", context: same)
        )
        #expect(
            TranslationPrompt.promptHash(engineID: "qwen3", context: base)
                != TranslationPrompt.promptHash(
                    engineID: "qwen3",
                    context: context(glossary: ["ліс=forest"], extra: "Keep places.")
                )
        )
        #expect(
            TranslationPrompt.promptHash(engineID: "qwen3", context: base)
                != TranslationPrompt.promptHash(
                    engineID: "qwen3",
                    context: context(glossary: ["ліс=wood"], extra: "Keep names.")
                )
        )
        #expect(
            TranslationPrompt.promptHash(engineID: "qwen3", context: base)
                != TranslationPrompt.promptHash(
                    engineID: "qwen3",
                    context: context(target: "de", glossary: ["ліс=forest"], extra: "Keep names.")
                )
        )
        #expect(
            TranslationPrompt.promptHash(engineID: "qwen3", context: base)
                != TranslationPrompt.promptHash(engineID: "gemma", context: base)
        )

        let first = TranslationPrompt(sentence: "Перше.", context: base)
        let second = TranslationPrompt(sentence: "Друге.", context: base)
        #expect(first.promptHash == second.promptHash)
    }

    @Test func previousSentencesStayBeforeTheSentenceToTranslate() throws {
        let previous = ["ПЕРШЕ РЕЧЕННЯ.", "ДРУГЕ РЕЧЕННЯ."]
        let prompt = TranslationPrompt(
            sentence: "ЦЕ РЕЧЕННЯ.",
            context: context(previous: previous)
        )

        let marker = "Sentence to translate:"
        let tail = try #require(prompt.text.components(separatedBy: marker).last)
        let lines = tail.components(separatedBy: .newlines).filter { !$0.isEmpty }

        #expect(lines.first == "ЦЕ РЕЧЕННЯ.")
        #expect(lines.dropFirst().allSatisfy { !previous.contains($0) })
        #expect(!tail.contains("ПЕРШЕ РЕЧЕННЯ."))
        #expect(!tail.contains("ДРУГЕ РЕЧЕННЯ."))
        #expect(tail.contains("Return only the translation"))
        #expect(prompt.text.contains("do not translate them"))
    }

    @Test func atMostThreePreviousSentencesAreUsed() {
        let prompt = TranslationPrompt(
            sentence: "ЦЕ.",
            context: context(previous: ["ОДИН.", "ДВА.", "ТРИ.", "ЧОТИРИ."])
        )

        #expect(!prompt.text.contains("ОДИН."))
        #expect(prompt.text.contains("ДВА."))
        #expect(prompt.text.contains("ТРИ."))
        #expect(prompt.text.contains("ЧОТИРИ."))
    }
}
