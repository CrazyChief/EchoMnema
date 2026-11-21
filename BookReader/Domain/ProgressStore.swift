import Foundation
import SwiftData

/// Owns the persisted reading cursor. Sentence boundaries, pause and the
/// background notification all funnel through here, so a swipe-up kill loses
/// at most the sentence that was being spoken.
@MainActor
final class ProgressStore {
    private let context: ModelContext
    private let book: Book
    private var sentence: SentenceID?
    private var audioOffset: TimeInterval = 0
    private var finished = false

    init(context: ModelContext, book: Book) {
        self.context = context
        self.book = book
        guard let progress = book.progress else { return }
        sentence = SentenceID(bookID: book.id, chapter: progress.chapterIndex, index: progress.sentenceIndex)
        audioOffset = progress.audioSeconds
        finished = progress.finished
    }

    /// Every spoken-sentence boundary persists immediately; the next launch
    /// never waits for a graceful pause.
    func record(_ sentence: SentenceID, audioOffset: TimeInterval = 0) {
        guard sentence.bookID == book.id else { return }
        self.sentence = sentence
        self.audioOffset = audioOffset
        finished = false
        write()
    }

    /// Pause and `scenePhase == .background` re-commit the current cursor,
    /// including how far playback got inside the sentence.
    func commit(audioOffset: TimeInterval? = nil) {
        if let audioOffset { self.audioOffset = audioOffset }
        guard sentence != nil else { return }
        write()
    }

    /// The book's last sentence completed.
    func finish() {
        guard sentence != nil else { return }
        finished = true
        write()
    }

    /// "Start over" keeps the row but points it back at the first sentence.
    func reset() {
        sentence = SentenceID(bookID: book.id, chapter: 0, index: 0)
        audioOffset = 0
        finished = false
        write()
    }

    /// Sentence-based completion, shared by the library ring and the detail CTA.
    nonisolated static func fraction(for book: Book) -> Double {
        guard let progress = book.progress else { return 0 }
        if progress.finished { return 1 }

        let chapters = book.chapters.sorted { $0.index < $1.index }
        let total = chapters.reduce(0) { $0 + $1.sentenceIDs.count }
        guard total > 0 else { return 0 }

        let completed = chapters.filter { $0.index < progress.chapterIndex }
            .reduce(0) { $0 + $1.sentenceIDs.count }
        let current = chapters.first { $0.index == progress.chapterIndex }?.sentenceIDs.count ?? 0
        let index = min(max(progress.sentenceIndex, 0), current)
        return min(max(Double(completed + index) / Double(total), 0), 1)
    }

    private func write() {
        let progress = book.progress ?? {
            let row = ReadingProgress()
            context.insert(row)
            book.progress = row
            return row
        }()

        if let sentence {
            progress.chapterIndex = sentence.chapter
            progress.sentenceIndex = sentence.index
        }
        progress.audioSeconds = audioOffset
        progress.updatedAt = .now
        progress.finished = finished
        try? context.save()
    }
}
