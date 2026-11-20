import Foundation

struct Sentence: Codable, Equatable {
    let id: SentenceID
    let text: String
}

struct Paragraph: Codable, Equatable {
    let sentences: [Sentence]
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
}
