import Foundation

/// Pre-synthesis guard for text that was extracted before the importers
/// learned to join line-wrap hyphens. A hyphen between a letter and a
/// lowercase word after whitespace is a wrap artefact; digits, capitals,
/// dialogue dashes and joined compounds are left alone.
enum NarrationTextNormalizer {
    static func joinHyphenated(_ text: String) -> String {
        text.replacingOccurrences(
            of: "(?<=\\p{L})[-‑\u{00AD}]\\s+(?=\\p{Ll})",
            with: "",
            options: .regularExpression
        )
    }
}
