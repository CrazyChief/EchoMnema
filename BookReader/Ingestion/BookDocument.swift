import Foundation

struct Sentence: Codable, Equatable {
    let id: SentenceID
    let text: String
}

struct Paragraph: Codable, Equatable {
    let sentences: [Sentence]
    /// 0-based source-page index for formats that have pages; `nil` for
    /// reflowable text and for `text.json` files written before T062.
    let page: Int?

    init(sentences: [Sentence], page: Int? = nil) {
        self.sentences = sentences
        self.page = page
    }
}

/// Canonical extracted text, persisted as `text.json`.
struct BookDocument: Codable, Equatable {
    /// Nested because `Chapter` is already the SwiftData record type.
    struct Chapter: Codable, Equatable {
        let index: Int
        let title: String?
        let paragraphs: [Paragraph]
    }

    let chapters: [Chapter]

    var totalSentences: Int {
        chapters.reduce(0) { total, chapter in
            total + chapter.paragraphs.reduce(0) { $0 + $1.sentences.count }
        }
    }

    func sentence(at id: SentenceID) -> Sentence? {
        guard let chapter = chapters.first(where: { $0.index == id.chapter }) else { return nil }
        for paragraph in chapter.paragraphs {
            if let sentence = paragraph.sentences.first(where: { $0.id == id }) {
                return sentence
            }
        }
        return nil
    }

    /// Returns `-1` when the sentence is not in the document.
    func chapterIndex(for id: SentenceID) -> Int {
        chapters.first { chapter in
            chapter.paragraphs.contains { $0.sentences.contains { $0.id == id } }
        }?.index ?? -1
    }

    /// Number of source pages. Zero for reflowable formats and for files
    /// extracted before T062; a trailing blank page is not counted.
    var pageCount: Int {
        chapters.reduce(0) { count, chapter in
            chapter.paragraphs.reduce(count) { max($0, ($1.page ?? -1) + 1) }
        }
    }

    /// 1-based page a sentence sits on, matching the printed page number.
    func page(for id: SentenceID) -> Int? {
        guard let chapter = chapters.first(where: { $0.index == id.chapter }) else { return nil }
        for paragraph in chapter.paragraphs
        where paragraph.sentences.contains(where: { $0.id == id }) {
            return paragraph.page.map { $0 + 1 }
        }
        return nil
    }

    /// "Page N of M" in the book's language, or `nil` when the sentence has no
    /// page. PDFs have no declared language, so the opening text picks the term.
    func pageLabel(for id: SentenceID?, language: String) -> String? {
        guard let id, let page = page(for: id), pageCount > 0 else { return nil }
        let ukrainian = language.hasPrefix("uk") || (language == "und" && opensInUkrainian)
        return ukrainian ? "Стор. \(page) з \(pageCount)" : "Page \(page) of \(pageCount)"
    }

    /// A PDF carries no metadata language here; the first two thousand
    /// characters are enough to tell Cyrillic from Latin.
    var opensInUkrainian: Bool {
        var sample = ""
        outer: for chapter in chapters {
            for paragraph in chapter.paragraphs {
                for sentence in paragraph.sentences {
                    sample += sentence.text
                    if sample.count >= 2000 { break outer }
                }
            }
        }
        let cyrillic = sample.unicodeScalars.filter { (0x0400...0x04FF).contains($0.value) }.count
        let latin = sample.unicodeScalars.filter { (0x0041...0x007A).contains($0.value) }.count
        return cyrillic > latin
    }
}
