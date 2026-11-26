import Foundation

/// Everything a promptable engine may use on top of the source sentences
/// (`docs/01-architecture.md` §6, `docs/02-features.md` F11).
struct TranslationContext: Equatable, Sendable {
    var sourceLanguage: String = "uk"
    var targetLanguage: String
    var previousSentences: [String] = []
    var chapterTitle: String?
    var bookTitle: String?
    var bookAuthor: String?
    var glossary: [String] = []
    var extraPrompt: String?
}

/// Errors the UI can render verbatim.
enum TranslationEngineError: Error, Equatable, LocalizedError {
    /// The Apple framework does not pair these languages on this OS/device.
    case unsupportedPair(source: String, target: String)

    var errorDescription: String? {
        switch self {
        case let .unsupportedPair(source, target):
            "This device cannot translate \(source.uppercased()) to \(target.uppercased())."
        }
    }
}

/// The seam between the reading pipeline and any translation runtime
/// (`docs/01-architecture.md` §6).
protocol TranslationEngine: AnyObject {
    static var engineID: String { get }
    /// 0 means the engine cannot use context or extra instructions (Apple).
    static var maxContextSentences: Int { get }
    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String]
}

extension TranslationEngine {
    static var supportsPrompt: Bool { maxContextSentences > 0 }
}
