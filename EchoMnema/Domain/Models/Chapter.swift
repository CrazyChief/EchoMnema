import Foundation
import SwiftData

@Model
final class Chapter {
    var index: Int
    var title: String?
    var sentenceIDs: [String]
    var wordCount: Int
    var book: Book?

    init(index: Int, title: String? = nil, sentenceIDs: [String] = [], wordCount: Int = 0) {
        self.index = index
        self.title = title
        self.sentenceIDs = sentenceIDs
        self.wordCount = wordCount
    }
}
