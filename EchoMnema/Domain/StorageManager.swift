import Foundation

/// Rebuildable caches: synthesised audio, translations and downloaded models.
/// Book text (`Books/`), highlights and reading progress live outside these
/// roots and are never touched by accounting or purges (T052).
struct StorageManager: Sendable {
    struct Usage: Sendable, Equatable {
        var audioBytes: Int64 = 0
        var translationBytes: Int64 = 0
        var modelBytes: Int64 = 0

        var totalBytes: Int64 { audioBytes + translationBytes + modelBytes }
    }

    struct BookUsage: Sendable, Equatable, Identifiable {
        let bookID: UUID
        var audioBytes: Int64
        var translationBytes: Int64

        var id: UUID { bookID }
        var totalBytes: Int64 { audioBytes + translationBytes }
    }

    struct Report: Sendable, Equatable {
        var usage: Usage
        /// One row per book with cache files, largest first.
        var books: [BookUsage]
    }

    /// Same budget the audio cache enforces while writing; this pass also trims
    /// folders left by an older build or a crashed write.
    static let audioLimitBytes = AudioCache.defaultLimitBytes

    let audioRoot: URL
    let translationRoot: URL
    let modelRoot: URL

    init(
        audioRoot: URL = AudioCache.defaultRoot,
        translationRoot: URL = TranslationCache.defaultRoot,
        modelRoot: URL = ModelRegistry.defaultStorageRoot
    ) {
        self.audioRoot = audioRoot
        self.translationRoot = translationRoot
        self.modelRoot = modelRoot
    }

    // MARK: - Accounting

    func report() -> Report {
        let audioByBook = Self.bytesByBook(in: audioRoot)
        let translationByBook = Self.bytesByBook(in: translationRoot)
        let books = Set(audioByBook.keys).union(translationByBook.keys).map { id in
            BookUsage(
                bookID: id,
                audioBytes: audioByBook[id] ?? 0,
                translationBytes: translationByBook[id] ?? 0
            )
        }
        return Report(
            usage: Usage(
                audioBytes: Self.allocatedBytes(in: audioRoot),
                translationBytes: Self.allocatedBytes(in: translationRoot),
                modelBytes: Self.allocatedBytes(in: modelRoot)
            ),
            books: books.sorted {
                ($0.totalBytes, $0.bookID.uuidString) > ($1.totalBytes, $1.bookID.uuidString)
            }
        )
    }

    /// Allocated bytes, the same unit `du` reports, so the settings row and the
    /// shell agree on the same folders.
    static func allocatedBytes(in root: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let files = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys
        ) else { return 0 }

        var total: Int64 = 0
        for case let url as URL in files {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        return total
    }

    private static func bytesByBook(in root: URL) -> [UUID: Int64] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey]
        )) ?? []
        var result: [UUID: Int64] = [:]
        for url in contents {
            guard url.lastPathComponent.first != ".",
                  let id = UUID(uuidString: url.lastPathComponent),
                  (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            else { continue }
            result[id] = allocatedBytes(in: url)
        }
        return result
    }

    // MARK: - Caps

    /// Evicts the least recently used audio files until the folder fits the cap.
    /// Playback keeps the buffers already handed to the audio graph in memory,
    /// so the current sentence still finishes.
    @discardableResult
    func enforceAudioCap(limitBytes: Int64 = StorageManager.audioLimitBytes) -> Int {
        let keys: [URLResourceKey] = [
            .fileSizeKey,
            .contentModificationDateKey,
            .totalFileAllocatedSizeKey,
            .isDirectoryKey,
        ]
        guard let files = FileManager.default.enumerator(
            at: audioRoot,
            includingPropertiesForKeys: keys
        ) else { return 0 }

        var entries: [(url: URL, bytes: Int64, modified: Date)] = []
        var total: Int64 = 0
        for case let url as URL in files {
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isDirectory != true
            else { continue }
            let bytes = Int64(
                values.totalFileAllocatedSize ?? values.fileSize ?? 0
            )
            entries.append((url, bytes, values.contentModificationDate ?? .distantPast))
            total += bytes
        }

        var removed = 0
        for entry in entries.sorted(by: {
            ($0.modified, $0.url.path) < ($1.modified, $1.url.path)
        }) where total > limitBytes {
            try? FileManager.default.removeItem(at: entry.url)
            total -= entry.bytes
            removed += 1
        }
        if removed > 0 { removeEmptyDirectories(in: audioRoot) }
        return removed
    }

    // MARK: - Purges

    /// One book or the whole audio cache. Books and progress are elsewhere.
    func purgeAudio(bookID: UUID? = nil) {
        if let bookID {
            try? FileManager.default.removeItem(
                at: audioRoot.appendingPathComponent(bookID.uuidString, isDirectory: true)
            )
        } else {
            try? FileManager.default.removeItem(at: audioRoot)
        }
    }

    /// Translations are unbounded per book but purgeable one book at a time.
    func purgeTranslations(bookID: UUID? = nil) {
        if let bookID {
            try? FileManager.default.removeItem(
                at: translationRoot.appendingPathComponent(bookID.uuidString, isDirectory: true)
            )
        } else {
            try? FileManager.default.removeItem(at: translationRoot)
        }
    }

    /// Models are deleted only on an explicit action, never by the LRU pass.
    func purgeModels() {
        try? FileManager.default.removeItem(at: modelRoot)
    }

    /// Every rebuildable cache. `Books/` and SwiftData progress are untouched.
    func purgeAllCaches() {
        purgeAudio()
        purgeTranslations()
        purgeModels()
    }

    private func removeEmptyDirectories(in root: URL) {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey]
        ) else { return }
        let directories = enumerator.compactMap { $0 as? URL }
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
            .sorted { $0.pathComponents.count > $1.pathComponents.count }
        for directory in directories {
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
            if contents.isEmpty { try? FileManager.default.removeItem(at: directory) }
        }
    }
}
