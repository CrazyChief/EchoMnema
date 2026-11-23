import Foundation
import Testing
@testable import BookReader

@Suite("Number speller")
struct NumberSpellerTests {
    private let cases: [(input: String, expected: String)] = [
        ("0", "нуль"),
        ("1", "один"),
        ("2", "два"),
        ("5", "пʼять"),
        ("11", "одинадцять"),
        ("21", "двадцять один"),
        ("61", "шістдесят один"),
        ("100", "сто"),
        ("101", "сто один"),
        ("163", "сто шістдесят три"),
        ("999", "девʼятсот девʼяносто девʼять"),
        ("1000", "тисяча"),
        ("1001", "тисяча один"),
        ("1945 році", "тисяча девʼятсот сорок пʼять році"),
        ("2000", "дві тисячі"),
        ("4389", "чотири тисячі триста вісімдесят девʼять"),
        ("5000", "пʼять тисяч"),
        ("12 000", "дванадцять тисяч"),
        ("21 000", "двадцять одна тисяча"),
        ("22 000", "двадцять дві тисячі"),
        ("25 000", "двадцять пʼять тисяч"),
        ("100 000", "сто тисяч"),
        ("1 000 000", "один мільйон"),
        ("2 000 000", "два мільйони"),
        ("1 000 000 000", "один мільярд"),
        ("3 000 000 000", "три мільярди"),
        ("5 000 000 000", "пʼять мільярдів"),
        (
            "999 999 999 999",
            "девʼятсот девʼяносто девʼять мільярдів девʼятсот девʼяносто девʼять мільйонів "
                + "девʼятсот девʼяносто девʼять тисяч девʼятсот девʼяносто девʼять"
        ),
        ("007", "нуль нуль сім"),
        ("3,14", "три кома один чотири"),
        ("1,05", "один кома нуль пʼять"),
        ("2 книги", "дві книги"),
        ("1 книга", "одна книга"),
        ("(61)", "(шістдесят один)"),
        ("5-й", "5-й"),
        ("COVID-19", "COVID-19"),
        ("1945–1950", "1945–1950"),
        ("3-5", "3-5"),
        ("v1.2.3", "v1.2.3"),
        ("1.2.3", "1.2.3"),
        ("У 2020 100 людей", "У дві тисячі двадцять сто людей"),
        ("https://example.com/61", "https://example.com/61"),
        ("john61@example.com", "john61@example.com"),
    ]

    @Test func spellsUkrainianCardinalsAndLeavesKnownGapsAlone() {
        for (input, expected) in cases {
            #expect(
                NumberSpeller.spell(input, language: "uk") == expected,
                "input: \(input.debugDescription)"
            )
        }
    }

    @Test func leavesOtherLanguagesUntouched() {
        #expect(NumberSpeller.spell("61 items", language: "en") == "61 items")
        #expect(NumberSpeller.spell("61", language: "und") == "61")
    }

    @Test func queueSpellsBeforeTheCacheKeyAndReplaysFromCache() async throws {
        let engine = RecordingEngine()
        let cache = AudioCache(
            root: FileManager.default.temporaryDirectory
                .appendingPathComponent("NumberSpellerTests-\(UUID().uuidString)", isDirectory: true)
        )
        let sentence = Sentence(
            id: SentenceID(bookID: UUID(), chapter: 0, index: 0),
            text: "У 61 році жило 4389 людей."
        )
        let spoken = "У шістдесят один році жило чотири тисячі триста вісімдесят девʼять людей."

        let queue = SynthesisQueue(engine: engine, cache: cache)
        await queue.load([sentence], voice: "voice", rate: 1, language: "uk")
        _ = try await queue.next()
        #expect(engine.recorded == [spoken])

        let key = AudioCache.key(
            text: spoken,
            voiceID: "voice",
            engineID: RecordingEngine.engineID,
            rate: 1
        )
        let url = await cache.fileURL(bookID: sentence.id.bookID, key: key)
        #expect(FileManager.default.fileExists(atPath: url.path))

        let replay = SynthesisQueue(engine: engine, cache: cache)
        await replay.load([sentence], voice: "voice", rate: 1, language: "uk")
        _ = try await replay.next()
        #expect(engine.recorded.count == 1)
    }
}

private final class RecordingEngine: TTSEngine {
    static let engineID = "number-speller-recording"
    let requiresModelID = "number-speller-recording"

    private let lock = NSLock()
    private var texts: [String] = []

    var recorded: [String] {
        lock.lock()
        defer { lock.unlock() }
        return texts
    }

    func load(progress: (Double) -> Void) async throws {}
    func unload() {}

    func voices() -> [Voice] {
        [Voice(id: "voice", name: "Recording", language: "uk", gender: .female)]
    }

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        lock.lock()
        texts.append(text)
        lock.unlock()
        return Array(repeating: 0.1, count: max(1, text.count * 1_200))
    }
}
