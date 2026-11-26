import CryptoKit
import Foundation

/// Translations on disk per book, keyed by sentence + engine + target language
/// + prompt hash. Re-listening reads the file map instead of the engine; a
/// prompt or language change misses by construction and stale entries are
/// dropped (`docs/01-architecture.md` §3, T043).
actor TranslationCache {
    private struct Entry {
        let chapter: Int
        let promptHash: String
        let url: URL
        var modified: Date
        var sequence: UInt64
    }

    let root: URL
    /// Keep translations for the most recently used chapters only; nil keeps
    /// every chapter.
    let chapterWindow: Int?
    private var books: [UUID: [String: Entry]] = [:]
    private var nextSequence: UInt64 = 0

    init(root: URL = TranslationCache.defaultRoot, chapterWindow: Int? = nil) {
        self.root = root
        self.chapterWindow = chapterWindow
    }

    nonisolated static var defaultRoot: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Translations", isDirectory: true)
    }

    /// Fields are separated so `"ab" + "c"` and `"a" + "bc"` never collide.
    nonisolated static func key(
        text: String,
        engineID: String,
        targetLanguage: String,
        promptHash: String
    ) -> String {
        let material = "\(text)|\(engineID)|\(targetLanguage)|\(promptHash)"
        return SHA256.hash(data: Data(material.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    func get(_ key: String, bookID: UUID) -> String? {
        var entries = load(bookID)
        guard var entry = entries[key] else { return nil }
        guard let text = try? String(contentsOf: entry.url, encoding: .utf8) else {
            entries[key] = nil
            books[bookID] = entries
            return nil
        }
        nextSequence += 1
        entry.modified = Date()
        entry.sequence = nextSequence
        entries[key] = entry
        books[bookID] = entries
        try? FileManager.default.setAttributes(
            [.modificationDate: entry.modified],
            ofItemAtPath: entry.url.path
        )
        return text
    }

    func put(_ key: String, text: String, bookID: UUID, chapter: Int, promptHash: String) {
        var entries = load(bookID)
        let url = fileURL(bookID, key: key, chapter: chapter, promptHash: promptHash)
        do {
            try FileManager.default.createDirectory(
                at: directory(bookID),
                withIntermediateDirectories: true
            )
            try Data(text.utf8).write(to: url, options: .atomic)
        } catch {
            return // A cache that cannot be written is a cache miss on the next read.
        }
        if let old = entries[key], old.url != url {
            try? FileManager.default.removeItem(at: old.url)
        }
        nextSequence += 1
        entries[key] = Entry(
            chapter: chapter,
            promptHash: promptHash,
            url: url,
            modified: Date(),
            sequence: nextSequence
        )
        evictOutsideWindow(&entries)
        books[bookID] = entries
    }

    /// Drops every translation not built under `promptHash` (the caller passes
    /// the hash of the new prompt). A non-zero count is the "re-translating"
    /// warning the reader shows.
    @discardableResult
    func invalidate(promptHash: String, bookID: UUID? = nil) -> Int {
        var dropped = 0
        for id in bookID.map { [$0] } ?? storedBookIDs() {
            var entries = load(id)
            let stale = entries.filter { $0.value.promptHash != promptHash }
            for (key, entry) in stale {
                try? FileManager.default.removeItem(at: entry.url)
                entries[key] = nil
            }
            dropped += stale.count
            books[id] = entries
            if entries.isEmpty { try? FileManager.default.removeItem(at: directory(id)) }
        }
        return dropped
    }

    /// Removes one book's translations. Book text (`Books/<bookID>`) and the
    /// SwiftData progress row live elsewhere and are untouched.
    func purge(bookID: UUID) {
        books[bookID] = nil
        try? FileManager.default.removeItem(at: directory(bookID))
    }

    /// Removes the whole translation cache. Book text and progress live
    /// elsewhere and are never touched.
    func purgeAll() {
        try? FileManager.default.removeItem(at: root)
        books.removeAll()
    }

    // MARK: - Files

    private func storedBookIDs() -> [UUID] {
        let contents = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil
        )
        return (contents ?? []).compactMap { UUID(uuidString: $0.lastPathComponent) }
    }

    private func directory(_ bookID: UUID) -> URL {
        root.appendingPathComponent(bookID.uuidString, isDirectory: true)
    }

    /// Chapter and prompt hash ride in the name so eviction and invalidation
    /// never rewrite the book's whole map.
    private func fileURL(
        _ bookID: UUID,
        key: String,
        chapter: Int,
        promptHash: String
    ) -> URL {
        directory(bookID)
            .appendingPathComponent("\(chapter)-\(promptHash)-\(key).txt", isDirectory: false)
    }

    private func load(_ bookID: UUID) -> [String: Entry] {
        if let cached = books[bookID] { return cached }
        let folder = directory(bookID)
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else {
            return [:]
        }
        var entries: [String: Entry] = [:]
        for url in urls where url.pathExtension.lowercased() == "txt" {
            let parts = url.deletingPathExtension().lastPathComponent
                .split(separator: "-", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, let chapter = Int(parts[0]), !parts[2].isEmpty else { continue }
            let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            entries[String(parts[2])] = Entry(
                chapter: chapter,
                promptHash: String(parts[1]),
                url: url,
                modified: modified,
                sequence: 0
            )
        }
        books[bookID] = entries
        return entries
    }

    private func evictOutsideWindow(_ entries: inout [String: Entry]) {
        guard let window = chapterWindow, window > 0 else { return }
        let latest = Dictionary(grouping: entries.values, by: \.chapter)
            .mapValues { chapter in
                chapter.max { ($0.modified, $0.sequence) < ($1.modified, $1.sequence) }!
            }
        guard latest.count > window else { return }
        let kept = Set(
            latest.sorted { ($0.value.modified, $0.value.sequence) > ($1.value.modified, $1.value.sequence) }
                .prefix(window)
                .map(\.key)
        )
        for (key, entry) in entries where !kept.contains(entry.chapter) {
            try? FileManager.default.removeItem(at: entry.url)
            entries[key] = nil
        }
    }
}
