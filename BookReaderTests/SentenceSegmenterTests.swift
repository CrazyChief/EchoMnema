import Foundation
import Testing
@testable import BookReader

@Suite("SentenceSegmenter")
struct SentenceSegmenterTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let input: String
        let expected: [String]

        var testDescription: String { name }
    }

    static let english: [Case] = [
        Case(
            name: "plain two sentences",
            input: "The rain stopped. The sun came out.",
            expected: ["The rain stopped.", "The sun came out."]
        ),
        Case(
            name: "title Mr.",
            input: "Mr. Smith arrived at noon.",
            expected: ["Mr. Smith arrived at noon."]
        ),
        Case(
            name: "initials J. R. R.",
            input: "J. R. R. Tolkien wrote the book.",
            expected: ["J. R. R. Tolkien wrote the book."]
        ),
        Case(
            name: "abbreviations e.g. and i.e.",
            input: "Use a fruit, e.g. an apple, or a root, i.e. a carrot.",
            expected: ["Use a fruit, e.g. an apple, or a root, i.e. a carrot."]
        ),
        Case(
            name: "decimal number",
            input: "The value is 3.14 exactly.",
            expected: ["The value is 3.14 exactly."]
        ),
        Case(
            name: "grouped terminators",
            input: "Really?! Yes!! Fine.",
            expected: ["Really?!", "Yes!!", "Fine."]
        ),
        Case(
            name: "closing straight quote after terminator",
            input: "He asked: \"Are you sure?\" She nodded.",
            expected: ["He asked: \"Are you sure?\"", "She nodded."]
        ),
        Case(
            name: "closing curly quote",
            input: "\u{201C}Hello.\u{201D} She left.",
            expected: ["\u{201C}Hello.\u{201D}", "She left."]
        ),
        Case(
            name: "ellipsis stays inside the sentence",
            input: "He paused... then continued.",
            expected: ["He paused... then continued."]
        ),
        Case(
            name: "titles Dr. and Prof.",
            input: "Dr. Brown met Prof. Green.",
            expected: ["Dr. Brown met Prof. Green."]
        ),
    ]

    static let ukrainian: [Case] = [
        Case(
            name: "plain two sentences",
            input: "Місто прокидалося поволі. Туман стелився над рікою.",
            expected: ["Місто прокидалося поволі.", "Туман стелився над рікою."]
        ),
        Case(
            name: "title проф.",
            input: "Проф. Шевченко читає лекцію.",
            expected: ["Проф. Шевченко читає лекцію."]
        ),
        Case(
            name: "abbreviations т.д. and т.п.",
            input: "Купив хліб, молоко т.д. і т.п. та ще дещо.",
            expected: ["Купив хліб, молоко т.д. і т.п. та ще дещо."]
        ),
        Case(
            name: "decimal and a non-dialogue dash",
            input: "Ціна — 3.14 гривні.",
            expected: ["Ціна — 3.14 гривні."]
        ),
        Case(
            name: "ordinals keep their hyphens",
            input: "Це 2-й розділ. А це 1890-ті роки.",
            expected: ["Це 2-й розділ.", "А це 1890-ті роки."]
        ),
        Case(
            name: "grouped terminators",
            input: "Ти прийдеш?! Так!! Гаразд.",
            expected: ["Ти прийдеш?!", "Так!!", "Гаразд."]
        ),
        Case(
            name: "closing guillemet after terminator",
            input: "Вона запитала: «Справді?» Я кивнув.",
            expected: ["Вона запитала: «Справді?»", "Я кивнув."]
        ),
        Case(
            name: "closing curly quote",
            input: "Він сказав: \u{201C}Я прийду.\u{201D} Потім пішов.",
            expected: ["Він сказав: \u{201C}Я прийду.\u{201D}", "Потім пішов."]
        ),
        Case(
            name: "dialogue dashes start sentences",
            input: "— Привіт. — Добрий день.",
            expected: ["— Привіт.", "— Добрий день."]
        ),
        Case(
            name: "quoted ellipsis does not split",
            input: "Він лише знизав плечима: «…» і пішов.",
            expected: ["Він лише знизав плечима: «…» і пішов."]
        ),
    ]

    @Test(arguments: english + ukrainian)
    func segments(_ testCase: Case) {
        #expect(SentenceSegmenter.sentences(in: testCase.input) == testCase.expected)
    }

    @Test func tableHasTwentyCases() {
        #expect(Self.english.count == 10)
        #expect(Self.ukrainian.count == 10)
    }

    @Test func quotesNeverSplitASentence() {
        #expect(SentenceSegmenter.sentences(in: "«…»") == ["«…»"])
        #expect(SentenceSegmenter.sentences(in: "\u{201C}…\u{201D}") == ["\u{201C}…\u{201D}"])
        #expect(SentenceSegmenter.sentences(in: "Він сказав: «— Привіт.»") == ["Він сказав: «— Привіт.»"])
        #expect(SentenceSegmenter.sentences(in: "«— Привіт.»") == ["«— Привіт.»"])
    }

    @Test func neverEmitsEmptyOrWhitespaceSentences() {
        #expect(SentenceSegmenter.sentences(in: "   \n\t  ").isEmpty)
        #expect(SentenceSegmenter.sentences(in: "One.   \n  Two.") == ["One.", "Two."])
    }

    @Test func tenThousandSentencesSegmentUnder300Milliseconds() {
        let text = String(repeating: "Це речення для перевірки швидкості. ", count: 10_000)

        let start = ContinuousClock.now
        let sentences = SentenceSegmenter.sentences(in: text)
        let elapsed = ContinuousClock.now - start
        print("10 000 sentences segmented in \(elapsed)")

        #expect(sentences.count == 10_000)
        #expect(elapsed < .milliseconds(300), "10 000 sentences took \(elapsed)")
    }
}
