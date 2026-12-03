import Foundation
import Testing
@testable import EchoMnema

@Suite("TxtImporter")
struct TxtImporterTests {
    private final class BundleToken {}

    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000011")!
    private let title = "uk-novel"

    private func fixtureData() throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: "uk-novel", withExtension: "txt", subdirectory: "Fixtures/txt")
            ?? bundle.url(forResource: "uk-novel", withExtension: "txt")
        return try Data(contentsOf: #require(url))
    }

    @Test func importsChaptersAndParagraphs() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        #expect(document.chapters.count == 3)
        #expect(document.chapters.map(\.title) == ["Розділ 1", "Розділ 2", "Глава 3"])
        #expect(document.chapters.map(\.paragraphs.count) == [2, 2, 1])
        #expect(document.totalSentences == 10)
    }

    @Test func keepsFirstAndLastSentenceText() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)
        let sentences = document.chapters.flatMap { $0.paragraphs.flatMap(\.sentences) }

        #expect(sentences.first?.text == "Місто прокидалося поволі.")
        #expect(sentences.last?.text == "Дош ущух.")
    }

    @Test func neverEmitsEmptySentences() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        for chapter in document.chapters {
            #expect(!chapter.paragraphs.isEmpty)
            for paragraph in chapter.paragraphs {
                #expect(!paragraph.sentences.isEmpty)
                #expect(paragraph.sentences.allSatisfy { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
            }
        }
    }

    @Test func withoutHeadingsUsesFilenameAsOneChapter() {
        let document = TxtImporter.parse(
            data: Data("One line.\r\nAnother line.\r\n\r\nSecond paragraph.".utf8),
            bookID: bookID,
            title: "my-book"
        )

        #expect(document.chapters.count == 1)
        #expect(document.chapters[0].title == "my-book")
        #expect(document.chapters[0].paragraphs.count == 2)
        #expect(document.chapters[0].paragraphs[0].sentences.map(\.text) == ["One line.", "Another line."])
    }

    @Test func joinsWordWrappedByHyphen() {
        let document = TxtImporter.parse(
            data: Data("Це сво-\nїм словом. Будь-який інший.".utf8),
            bookID: bookID,
            title: "wrapped"
        )

        let sentences = document.chapters[0].paragraphs[0].sentences.map(\.text)
        #expect(sentences == ["Це своїм словом.", "Будь-який інший."])
    }

    @Test func keepsHyphenInCapitalisedCompoundAcrossALine() {
        #expect(TxtImporter.joiningLines(["Доу-", "Джонса"], separator: " ") == "Доу-Джонса")
        #expect(TxtImporter.joiningLines(["Нью- Йорку"], separator: " ") == "Нью-Йорку")
    }

    @Test func bareNumberStartsAChapter() {
        let document = TxtImporter.parse(
            data: Data("1\n\nFirst body.\n\n2\n\nSecond body.".utf8),
            bookID: bookID,
            title: "numbered"
        )

        #expect(document.chapters.count == 2)
        #expect(document.chapters.map(\.title) == ["1", "2"])
        #expect(document.chapters[0].paragraphs[0].sentences[0].text == "First body.")
    }

    @Test func sentenceIDsFollowChapters() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        #expect(document.sentence(at: SentenceID(bookID: bookID, chapter: 2, index: 1))?.text == "Дош ущух.")
    }

    @Test func sentenceIDsAreUniqueAcrossParagraphs() throws {
        let document = TxtImporter.parse(data: try fixtureData(), bookID: bookID, title: title)

        for chapter in document.chapters {
            let ids = chapter.paragraphs.flatMap { $0.sentences.map(\.id) }
            #expect(Set(ids).count == ids.count)
        }
        let first = document.chapters[0].paragraphs
        #expect(first[1].sentences[0].id.index == first[0].sentences.count)
    }

    // A wall-clock budget measures the machine as much as the code: the same 5 MB parse
    // took under 1 s on a laptop and 3.2 s on a shared CI runner, so as a gate it fails
    // on hardware rather than on regressions. These two pin the work instead — four
    // times the input must not cost four times as much per byte, and the import must
    // stay within a small multiple of walking its own text once, timed on the same
    // machine in the same run.
    @Test func importScalesWithInputNotWithItsSquare() {
        let small = measure(megabytes: 1)
        let large = measure(megabytes: 4)

        // 4x the input must be about 4x the sentences, so the two timings compare like work.
        #expect(large.sentences > small.sentences * 3)
        #expect(large.time / small.time < 8, "4x the input cost \(large.time / small.time)x the time")
    }

    @Test func importCostsFewScansOfItsOwnText() {
        let data = Data(text(megabytes: 5).utf8)

        // Baseline: one plain character walk over the same bytes, on this machine,
        // in this process. A slow runner stretches both numbers together.
        let scanStart = ContinuousClock.now
        var characters = 0
        for _ in String(decoding: data, as: UTF8.self) { characters += 1 }
        let scan = seconds(ContinuousClock.now - scanStart)

        let parseStart = ContinuousClock.now
        let document = TxtImporter.parse(data: data, bookID: bookID, title: "big")
        let parse = seconds(ContinuousClock.now - parseStart)

        // Measured on an M-series laptop: 45 ms to scan, 1.69 s to import — 37 scans.
        // The budget allows 100 so a slowdown of nearly 3x trips it while machine
        // differences, which move both numbers together, do not.
        print("5 MB: scan \(scan)s, import \(parse)s, ratio \(parse / scan)")
        #expect(characters > 2_000_000)
        #expect(document.chapters.count == 1)
        #expect(document.totalSentences > 20_000)
        #expect(parse < scan * 100, "import took \(parse)s; one scan of the same text took \(scan)s")
    }

    private func measure(megabytes: Int) -> (time: Double, sentences: Int) {
        let start = ContinuousClock.now
        let document = TxtImporter.parse(data: Data(text(megabytes: megabytes).utf8), bookID: bookID, title: "scale")
        return (seconds(ContinuousClock.now - start), document.totalSentences)
    }

    private func seconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
    }

    private func text(megabytes: Int) -> String {
        let paragraph = String(repeating: "Місто прокидалося поволі. Туман стелився над рікою. ", count: 3)
        var text = ""
        while text.utf8.count < megabytes * 1_000_000 { text += paragraph + "\n\n" }
        return text
    }
}
