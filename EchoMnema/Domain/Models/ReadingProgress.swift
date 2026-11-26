import Foundation
import SwiftData

@Model
final class ReadingProgress {
    var chapterIndex: Int
    var sentenceIndex: Int
    var audioSeconds: Double
    var updatedAt: Date
    var finished: Bool
    var book: Book?

    init(
        chapterIndex: Int = 0,
        sentenceIndex: Int = 0,
        audioSeconds: Double = 0,
        updatedAt: Date = .now,
        finished: Bool = false
    ) {
        self.chapterIndex = chapterIndex
        self.sentenceIndex = sentenceIndex
        self.audioSeconds = audioSeconds
        self.updatedAt = updatedAt
        self.finished = finished
    }
}
