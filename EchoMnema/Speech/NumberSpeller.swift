import Foundation

/// Spells standalone cardinal numbers as Ukrainian words before synthesis.
/// Other languages pass through unchanged. Ordinals, currency, clock times
/// and ranges are deliberately left alone (FI-01).
enum NumberSpeller {
    private enum Gender {
        case masculine
        case feminine
    }

    private static let candidates = try! NSRegularExpression(
        pattern: "(?:\\d{1,3}(?:[ \u{00A0}]\\d{3})+|\\d+)(?:[.,]\\d+)?"
    )

    private static let units = ["", "один", "два", "три", "чотири", "пʼять", "шість", "сім", "вісім", "девʼять"]
    private static let teens = [
        "десять", "одинадцять", "дванадцять", "тринадцять", "чотирнадцять",
        "пʼятнадцять", "шістнадцять", "сімнадцять", "вісімнадцять", "девʼятнадцять",
    ]
    private static let tens = [
        "", "", "двадцять", "тридцять", "сорок", "пʼятдесят", "шістдесят",
        "сімдесят", "вісімдесят", "девʼяносто",
    ]
    private static let hundreds = [
        "", "сто", "двісті", "триста", "чотириста", "пʼятсот",
        "шістсот", "сімсот", "вісімсот", "девʼятсот",
    ]
    private static let digits = ["нуль", "один", "два", "три", "чотири", "пʼять", "шість", "сім", "вісім", "девʼять"]

    private static let masculineNounsEndingInA = ["суддя", "ілля", "микола"]
    private static let femininePluralSuffixes = ["ги", "ки", "хи"]
    private static let skipAdjacent: Set<unichar> = [
        "-".utf16.first!, "‐".utf16.first!, "‑".utf16.first!, "‒".utf16.first!,
        "–".utf16.first!, "—".utf16.first!, "−".utf16.first!, ":".utf16.first!,
    ]

    static func spell(_ text: String, language: String) -> String {
        guard language.lowercased().hasPrefix("uk") else { return text }

        let source = text as NSString
        let matches = candidates.matches(in: text, range: NSRange(location: 0, length: source.length))
        var result = text
        for match in matches.reversed() {
            let range = match.range
            guard shouldSpell(range, in: source),
                  let replacement = spellToken(
                      source.substring(with: range),
                      followingWord: followingWord(after: range, in: source)
                  ),
                  let stringRange = Range(range, in: result)
            else { continue }
            result.replaceSubrange(stringRange, with: replacement)
        }
        return result
    }

    // MARK: - Token filter

    private static func shouldSpell(_ range: NSRange, in source: NSString) -> Bool {
        let before = range.location > 0 ? source.character(at: range.location - 1) : nil
        let afterIndex = range.location + range.length
        let after = afterIndex < source.length ? source.character(at: afterIndex) : nil

        if let before, skipAdjacent.contains(before) { return false }
        if let after, skipAdjacent.contains(after) { return false }
        if let before, isIdentifierCharacter(before) { return false }
        if let after, isIdentifierCharacter(after) { return false }

        // Dotted version shapes: 1.2.3 (the first candidate is "1.2").
        if let after, (after == 46 || after == 44), afterIndex + 1 < source.length,
           isDigit(source.character(at: afterIndex + 1)) { return false }
        if let before, (before == 46 || before == 44), range.location >= 2,
           isDigit(source.character(at: range.location - 2)) { return false }

        return !isInsideIdentifier(range, in: source)
    }

    private static func isInsideIdentifier(_ range: NSRange, in source: NSString) -> Bool {
        var start = range.location
        while start > 0, !isWhitespace(source.character(at: start - 1)) { start -= 1 }
        var end = range.location + range.length
        while end < source.length, !isWhitespace(source.character(at: end)) { end += 1 }
        let segment = source.substring(with: NSRange(location: start, length: end - start))
        return segment.contains("@") || segment.contains("://") || segment.lowercased().hasPrefix("www.")
    }

    private static func followingWord(after range: NSRange, in source: NSString) -> String? {
        var index = range.location + range.length
        while index < source.length, isWhitespace(source.character(at: index)) { index += 1 }
        var word = ""
        while index < source.length, isWordCharacter(source.character(at: index)) {
            word.append(Character(UnicodeScalar(source.character(at: index))!))
            index += 1
        }
        return word.isEmpty ? nil : word
    }

    // MARK: - Number words

    private static func spellToken(_ token: String, followingWord: String?) -> String? {
        let normalized = token.replacingOccurrences(of: "\u{00A0}", with: " ")
        if let separator = normalized.firstIndex(where: { $0 == "," || $0 == "." }) {
            let integerPart = String(normalized[..<separator])
            let fractionPart = String(normalized[normalized.index(after: separator)...])
            guard let integerWords = spellInteger(integerPart, gender: gender(for: followingWord)) else {
                return nil
            }
            let fractionWords = fractionPart.compactMap { $0.wholeNumberValue.flatMap { digits[$0] } }
            guard fractionWords.count == fractionPart.count, !fractionWords.isEmpty else { return nil }
            return "\(integerWords) кома \(fractionWords.joined(separator: " "))"
        }
        return spellInteger(normalized, gender: gender(for: followingWord))
    }

    private static func spellInteger(_ value: String, gender: Gender) -> String? {
        let digitsOnly = value.filter { $0.isNumber }
        guard digitsOnly.count == value.filter({ !$0.isWhitespace }).count,
              !digitsOnly.isEmpty, digitsOnly.count <= 12
        else { return nil }

        if digitsOnly.count > 1, digitsOnly.first == "0" {
            return digitsOnly.compactMap { $0.wholeNumberValue.flatMap { digits[$0] } }
                .joined(separator: " ")
        }
        guard let number = Int64(digitsOnly) else { return nil }
        return spellValue(number, gender: gender)
    }

    private static func spellValue(_ value: Int64, gender: Gender) -> String {
        guard value > 0 else { return "нуль" }

        let billions = value / 1_000_000_000 % 1_000
        let millions = value / 1_000_000 % 1_000
        let thousands = value / 1_000 % 1_000
        let units = value % 1_000

        var words: [String] = []
        if billions > 0 {
            words.append(spellGroup(billions, gender: .masculine))
            words.append(scaleForm(billions, ["мільярд", "мільярди", "мільярдів"]))
        }
        if millions > 0 {
            words.append(spellGroup(millions, gender: .masculine))
            words.append(scaleForm(millions, ["мільйон", "мільйони", "мільйонів"]))
        }
        if thousands > 0 {
            // "тисяча", not "одна тисяча", is how a narrator says 1000–1999.
            if thousands != 1 {
                words.append(spellGroup(thousands, gender: .feminine))
            }
            words.append(scaleForm(thousands, ["тисяча", "тисячі", "тисяч"]))
        }
        if units > 0 {
            words.append(spellGroup(units, gender: gender))
        }
        return words.joined(separator: " ")
    }

    private static func spellGroup(_ value: Int64, gender: Gender) -> String {
        let rest = Int(value % 100)
        var words: [String] = []
        if value >= 100 { words.append(hundreds[Int(value / 100)]) }
        if (10..<20).contains(rest) {
            words.append(teens[rest - 10])
        } else {
            if rest >= 20 { words.append(tens[rest / 10]) }
            let unit = rest % 10
            if unit > 0 { words.append(unitWord(unit, gender: gender)) }
        }
        return words.joined(separator: " ")
    }

    private static func unitWord(_ unit: Int, gender: Gender) -> String {
        switch (unit, gender) {
        case (1, .feminine): return "одна"
        case (2, .feminine): return "дві"
        default: return units[unit]
        }
    }

    private static func scaleForm(_ group: Int64, _ forms: [String]) -> String {
        let lastTwo = Int(group % 100)
        if (11...14).contains(lastTwo) { return forms[2] }
        switch group % 10 {
        case 1: return forms[0]
        case 2...4: return forms[1]
        default: return forms[2]
        }
    }

    private static func gender(for followingWord: String?) -> Gender {
        guard let word = followingWord?.lowercased(), !word.isEmpty else { return .masculine }
        if masculineNounsEndingInA.contains(word) { return .masculine }
        if word.hasSuffix("а") || word.hasSuffix("я") { return .feminine }
        if femininePluralSuffixes.contains(where: word.hasSuffix) { return .feminine }
        return .masculine
    }

    // MARK: - Character helpers

    private static func isDigit(_ character: unichar) -> Bool {
        CharacterSet.decimalDigits.contains(UnicodeScalar(character)!)
    }

    private static func isIdentifierCharacter(_ character: unichar) -> Bool {
        guard let scalar = UnicodeScalar(character) else { return false }
        return CharacterSet.alphanumerics.contains(scalar) || scalar == "_"
    }

    private static func isWhitespace(_ character: unichar) -> Bool {
        CharacterSet.whitespacesAndNewlines.contains(UnicodeScalar(character)!)
    }

    private static func isWordCharacter(_ character: unichar) -> Bool {
        guard let scalar = UnicodeScalar(character) else { return false }
        return CharacterSet.letters.contains(scalar) || "ʼ'’".unicodeScalars.contains(scalar)
    }
}
