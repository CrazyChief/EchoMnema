import Foundation

/// The exact sentence a book should resume at, derived from the persisted
/// `ReadingProgress` row. Clamping here means a stale row opens the nearest
/// sentence instead of the start of the book.
struct ReadingPosition: Hashable {
    let bookID: UUID
    let chapterIndex: Int
    let chapterNumber: Int
    let chapterCount: Int
    let sentenceIndex: Int
    let sentenceCount: Int
    let chapterTitle: String?

    init?(book: Book) {
        guard let progress = book.progress, !progress.finished else { return nil }

        let chapters = book.chapters.sorted { $0.index < $1.index }
        guard !chapters.isEmpty else { return nil }

        let chapterPosition = min(max(progress.chapterIndex, 0), chapters.count - 1)
        let chapter = chapters[chapterPosition]
        guard !chapter.sentenceIDs.isEmpty else { return nil }

        self.bookID = book.id
        self.chapterIndex = chapter.index
        self.chapterNumber = chapterPosition + 1
        self.chapterCount = chapters.count
        self.sentenceIndex = min(max(progress.sentenceIndex, 0), chapter.sentenceIDs.count - 1)
        self.sentenceCount = chapter.sentenceIDs.count
        self.chapterTitle = chapter.title
    }

    var sentenceID: SentenceID {
        SentenceID(bookID: bookID, chapter: chapterIndex, index: sentenceIndex)
    }

    /// "ch. 3 of 18"; the card appends " · 24%".
    var chapterLabel: String {
        "ch. \(chapterNumber) of \(chapterCount)"
    }

    /// Screen-reader detail: the visible UI never needs a raw sentence number.
    var sentenceLabel: String {
        "sentence \(sentenceIndex + 1) of \(sentenceCount)"
    }
}
