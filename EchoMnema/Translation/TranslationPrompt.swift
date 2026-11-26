import CryptoKit
import Foundation

/// The one place the promptable translation engines build their prompt and
/// cache identity (`docs/02-features.md` F11, T041).
///
/// The previous sentences sit in a block that says they are context only. Small
/// models otherwise translate them too and answer with three sentences for one.
struct TranslationPrompt: Sendable {
    /// The on-device models use a 2 048-token context; the prompt keeps half of
    /// it for the answer and the conversation tail.
    static let tokenBudget = 800
    static let maxContextSentences = 3

    let engineID: String
    let sentence: String
    let context: TranslationContext

    init(
        sentence: String,
        context: TranslationContext,
        engineID: String = LlamaTranslationEngine.engineID
    ) {
        self.sentence = sentence
        self.context = context
        self.engineID = engineID
    }

    static func build(
        context: TranslationContext,
        sentence: String,
        engineID: String = LlamaTranslationEngine.engineID
    ) -> String {
        TranslationPrompt(sentence: sentence, context: context, engineID: engineID).text
    }

    /// The chat template plus the context and the one sentence to translate.
    var text: String {
        assemble(previous: includedPreviousSentences)
    }

    /// The oldest sentences go first; the extra prompt is never dropped.
    var includedPreviousSentences: [String] {
        var kept = Array(
            context.previousSentences
                .filter { !$0.isEmpty }
                .suffix(Self.maxContextSentences)
        )
        while !kept.isEmpty, estimatedTokens(of: assemble(previous: kept)) > Self.tokenBudget {
            kept.removeFirst()
        }
        return kept
    }

    /// The prompt layer has no model tokenizer; three characters per token is a
    /// conservative estimate for Ukrainian and English.
    var estimatedTokens: Int { estimatedTokens(of: text) }

    /// Cache identity for the user-editable part of the prompt: engine, extra
    /// prompt, glossary and target language. The sentence is hashed separately
    /// by the cache (T043).
    var promptHash: String {
        Self.promptHash(engineID: engineID, context: context)
    }

    static func promptHash(
        engineID: String = LlamaTranslationEngine.engineID,
        context: TranslationContext
    ) -> String {
        let skeleton = [
            engineID,
            context.extraPrompt ?? "",
            context.glossary.joined(separator: "\n"),
            context.targetLanguage
        ].joined(separator: "\u{1F}")
        return SHA256.hash(data: Data(skeleton.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    private func assemble(previous: [String]) -> String {
        var lines = [
            "<|im_start|>system",
            "You are a precise literary translator. Translate "
                + "\(Self.languageName(context.sourceLanguage)) into "
                + "\(Self.languageName(context.targetLanguage)).",
            "<|im_end|>",
            "<|im_start|>user"
        ]

        if let bookTitle = context.bookTitle, !bookTitle.isEmpty {
            lines.append("Book: \(bookTitle)")
        }
        if let bookAuthor = context.bookAuthor, !bookAuthor.isEmpty {
            lines.append("Author: \(bookAuthor)")
        }
        if let chapterTitle = context.chapterTitle, !chapterTitle.isEmpty {
            lines.append("Chapter: \(chapterTitle)")
        }
        if !previous.isEmpty {
            lines.append("Previous source sentences, for context only — do not translate them:")
            lines.append(contentsOf: previous.map { "- \($0)" })
        }
        if !context.glossary.isEmpty {
            lines.append("Glossary (source → target):")
            lines.append(contentsOf: context.glossary.map(Self.glossaryLine))
        }
        if let extra = context.extraPrompt, !extra.isEmpty {
            lines.append("Style note: \(extra)")
        }

        lines.append("Sentence to translate:")
        lines.append(sentence)
        lines.append(
            "Return only the translation of the sentence above. Do not translate "
                + "the context, do not add notes, quotation marks, numbering, or the source text."
        )
        lines.append("/no_think")
        lines.append("<|im_end|>")
        lines.append("<|im_start|>assistant")
        // ChatML's assistant turn is opened with a newline; without it Qwen3
        // emits end-of-turn immediately.
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func glossaryLine(_ entry: String) -> String {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let equals = trimmed.firstIndex(of: "=") else { return "- \(trimmed)" }
        let term = trimmed[..<equals].trimmingCharacters(in: .whitespaces)
        let translation = trimmed[trimmed.index(after: equals)...]
            .trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty, !translation.isEmpty else { return "- \(trimmed)" }
        return "- \(term) → \(translation)"
    }

    private func estimatedTokens(of text: String) -> Int {
        max(1, (text.count + 2) / 3)
    }

    private static func languageName(_ code: String) -> String {
        switch code {
        case "uk": "Ukrainian"
        case "en": "English"
        case "de": "German"
        case "fr": "French"
        case "es": "Spanish"
        case "pl": "Polish"
        default: code.uppercased()
        }
    }
}
