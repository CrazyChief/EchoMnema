import Foundation

/// Rule-based sentence splitter for English and Ukrainian.
///
/// Character scanning keeps the rule order visible: a terminator is first checked
/// against the protection list, then consumed together with its trailing quotes.
enum SentenceSegmenter {
    private static let terminators: Set<Character> = [".", "!", "?", "\u{FF01}", "\u{FF1F}"]
    private static let dialogueDashes: Set<Character> = ["\u{2014}", "\u{2013}", "\u{2015}"]
    private static let closingMarks: Set<Character> = [
        "\u{00BB}", "\u{201D}", "\"", "'", "\u{2019}", ")", "]", "}", "\u{203A}",
    ]
    private static let dialoguePredecessors: Set<Character> =
        terminators
        .union(closingMarks)
        .union([":"])
    private static let openingMarks: Set<Character> = [
        "\u{00AB}", "\u{201C}", "\u{2018}", "(", "[", "{",
    ]

    /// Titles and abbreviations keep their period. "пан" has no period but is
    /// listed because Ukrainian dialogue tags also use the dotted form.
    private static let titles: Set<String> = [
        "mr", "mrs", "ms", "dr", "prof", "sr", "jr", "st", "vs",
        "проф", "пан", "п", "доц", "акад",
    ]
    private static let abbreviations: Set<String> = [
        "e.g.", "i.e.", "a.m.", "p.m.", "u.s.",
        "т.д.", "т.п.", "т.ін.", "і.т.д.", "і.т.п.", "див.", "рис.", "табл.",
    ]

    static func sentences(in text: String) -> [String] {
        guard !text.isEmpty else { return [] }

        let chars = Array(text)
        var sentences: [String] = []
        var start = 0
        var index = 0

        while index < chars.count {
            let character = chars[index]

            if dialogueDashes.contains(character), isDialogueStart(at: index, in: chars) {
                append(chars, from: start, to: index, into: &sentences)
                start = index
                index += 1
                continue
            }

            if terminators.contains(character) {
                if character == ".", isProtectedPeriod(at: index, in: chars) {
                    index += 1
                    continue
                }

                var end = index + 1
                while end < chars.count, terminators.contains(chars[end]) {
                    end += 1
                }
                // Closing quotes and brackets belong to the sentence that just ended.
                while end < chars.count, closingMarks.contains(chars[end]) {
                    end += 1
                }

                append(chars, from: start, to: end, into: &sentences)
                start = end
                index = end
                continue
            }

            index += 1
        }

        append(chars, from: start, to: chars.count, into: &sentences)
        return sentences
    }

    private static func append(
        _ chars: [Character],
        from start: Int,
        to end: Int,
        into sentences: inout [String]
    ) {
        guard start < end else { return }
        let text = String(chars[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sentences.append(text)
    }

    private static func isProtectedPeriod(at index: Int, in chars: [Character]) -> Bool {
        // Decimal point: 3.14.
        if index > 0, index + 1 < chars.count,
           chars[index - 1].isNumber, chars[index + 1].isNumber {
            return true
        }

        // Ellipses are one protected token and never a boundary, so "..." is not
        // three boundaries and "…" is not a boundary at all.
        if (index > 0 && chars[index - 1] == ".") || (index + 1 < chars.count && chars[index + 1] == ".") {
            return true
        }

        // First dot of a dotted abbreviation: e.g., i.e., т.д.
        if index + 2 < chars.count, chars[index + 1].isLetter, chars[index + 2] == "." {
            return true
        }

        guard index > 0, chars[index - 1].isLetter else { return false }

        // Rebuild the dotted token ending at this period: "Dr.", "e.g.", "J.".
        var cursor = index - 1
        var reversed: [Character] = []
        while cursor >= 0, chars[cursor].isLetter || chars[cursor] == "." {
            reversed.append(chars[cursor])
            cursor -= 1
        }
        guard !reversed.isEmpty else { return false }

        let core = String(reversed.reversed())
        if abbreviations.contains((core + ".").lowercased()) { return true }
        if titles.contains(core.lowercased()) { return true }

        // Initial: a single uppercase letter followed by a capitalised word, as in
        // "J. R. R. Tolkien".
        if core.count == 1, let letter = core.first, letter.isUppercase,
           let next = nextNonWhitespace(after: index + 1, in: chars), next.isUppercase {
            return true
        }
        return false
    }

    private static func nextNonWhitespace(after index: Int, in chars: [Character]) -> Character? {
        var cursor = index
        while cursor < chars.count, chars[cursor].isWhitespace { cursor += 1 }
        return cursor < chars.count ? chars[cursor] : nil
    }

    /// A dialogue dash starts a utterance only at the start of the text, of a line,
    /// or after a terminator/quote. This keeps "Ціна — 3.14" and "2-й" intact.
    private static func isDialogueStart(at index: Int, in chars: [Character]) -> Bool {
        var cursor = index - 1
        while cursor >= 0, chars[cursor].isWhitespace {
            if chars[cursor] == "\n" || chars[cursor] == "\r" { return true }
            cursor -= 1
        }
        guard cursor >= 0 else { return true }
        let previous = chars[cursor]
        // An opening quote owns the dash that follows it: «— Привіт» is one sentence.
        if openingMarks.contains(previous) { return false }
        return dialoguePredecessors.contains(previous)
    }
}
