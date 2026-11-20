import Foundation

/// Stable sentence identity: the cache key for TTS, translation and progress.
struct SentenceID: Hashable, Codable {
    let bookID: UUID
    let chapter: Int
    let index: Int
}
