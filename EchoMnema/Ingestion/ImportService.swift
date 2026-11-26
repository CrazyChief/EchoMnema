import CryptoKit
import Foundation
import SwiftData

/// One observable step of one file in a batch import.
struct ImportUpdate: Sendable, Equatable, Identifiable {
    enum Phase: Sendable, Equatable {
        case copying
        case parsing
        case finished
        case failed
    }

    /// Stable for the whole file, across phases, so the UI updates one row.
    let id: UUID
    let fileName: String
    let phase: Phase
    let bookID: UUID?
    let title: String?
    let message: String?
    let isDuplicate: Bool
    /// Source page count the finished import produced; 0 when the format has no pages.
    let pageCount: Int
    /// Running heads and page numbers removed from a PDF, for the import report.
    let removedLineCount: Int
    let removedLineExamples: [String]
    /// Chapter headings found in the PDF; 0 means the file imports as one chapter.
    let chapterCount: Int
}

/// Copies each picked file into the library, parses it into `text.json`, and inserts
/// the book row. One actor owns every write, so two imports cannot race the unique id.
actor ImportService {
    private let context: ModelContext
    private let rootDirectory: URL

    init(container: ModelContainer, rootDirectory: URL = ImportService.defaultRootDirectory) {
        self.context = ModelContext(container)
        self.rootDirectory = rootDirectory
    }

    static var defaultRootDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Books", isDirectory: true)
    }

    /// Per-file events. The stream finishes after the last file, so callers can
    /// update the library once instead of guessing when a batch is done.
    nonisolated func importBooks(from urls: [URL]) -> AsyncStream<ImportUpdate> {
        AsyncStream { continuation in
            let task = Task { await self.run(urls, continuation: continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(_ urls: [URL], continuation: AsyncStream<ImportUpdate>.Continuation) async {
        // A crash can leave a staged copy behind; it is never a book.
        try? FileManager.default.removeItem(at: rootDirectory.appendingPathComponent(".incoming", isDirectory: true))
        for url in urls where !Task.isCancelled {
            await importOne(url, continuation: continuation)
        }
        continuation.finish()
    }

    private func importOne(_ url: URL, continuation: AsyncStream<ImportUpdate>.Continuation) async {
        let fileID = UUID()
        let fileName = url.lastPathComponent
        let format = url.pathExtension.lowercased()
        let incoming = rootDirectory.appendingPathComponent(".incoming/\(fileID.uuidString)", isDirectory: true)
        var bookDirectory: URL?

        continuation.yield(update(id: fileID, fileName: fileName, phase: .copying))

        do {
            guard Self.supportedFormats.contains(format) else {
                throw ImportFailure.unsupported(format.isEmpty ? "file" : format)
            }

            // The picker URL is security-scoped and ephemeral: copy it before any
            // parse, then let the system scope go.
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            try FileManager.default.createDirectory(at: incoming, withIntermediateDirectories: true)
            let staged = incoming.appendingPathComponent("source.\(format)")
            try FileManager.default.copyItem(at: url, to: staged)

            let attributes = try FileManager.default.attributesOfItem(atPath: staged.path)
            guard let size = attributes[.size] as? Int64, size > 0 else { throw ImportFailure.emptyFile }

            let bookID = try Self.fingerprintID(of: staged, size: size)
            if let existing = try context.fetch(
                FetchDescriptor<Book>(predicate: #Predicate { $0.id == bookID })
            ).first {
                Self.discard(incoming)
                continuation.yield(
                    update(
                        id: fileID,
                        fileName: fileName,
                        phase: .finished,
                        bookID: existing.id,
                        title: existing.title,
                        isDuplicate: true
                    )
                )
                return
            }

            let destination = rootDirectory.appendingPathComponent(bookID.uuidString, isDirectory: true)
            // A folder without a row is crash debris; the new copy replaces it.
            if FileManager.default.fileExists(atPath: destination.path) {
                try FileManager.default.removeItem(at: destination)
            }
            try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: incoming, to: destination)
            Self.discard(incoming)
            bookDirectory = destination

            continuation.yield(update(id: fileID, fileName: fileName, phase: .parsing))

            let parsed = try Self.parse(fileAt: destination, format: format, bookID: bookID, fallbackTitle: url.deletingPathExtension().lastPathComponent)
            let textURL = destination.appendingPathComponent("text.json")
            try JSONEncoder().encode(parsed.document).write(to: textURL, options: .atomic)
            let coverURL = try Self.writeCover(parsed.cover, to: destination)

            let book = Book(
                id: bookID,
                title: parsed.title,
                author: parsed.author,
                format: format,
                sourcePath: destination.appendingPathComponent("source.\(format)").path,
                textPath: textURL.path,
                coverPath: coverURL?.path,
                sourceLanguage: parsed.language ?? "und",
                wordCount: Self.wordCount(of: parsed.document),
                pageCount: parsed.document.pageCount
            )
            book.chapters = parsed.document.chapters.map(Self.chapterRow)
            context.insert(book)
            try context.save()

            continuation.yield(
                update(
                    id: fileID,
                    fileName: fileName,
                    phase: .finished,
                    bookID: bookID,
                    title: book.title,
                    pageCount: parsed.document.pageCount,
                    removedLineCount: parsed.report.removedLineCount,
                    removedLineExamples: parsed.report.examples,
                    chapterCount: parsed.report.detectedChapterCount
                )
            )
        } catch {
            Self.discard(incoming)
            if let bookDirectory { try? FileManager.default.removeItem(at: bookDirectory) }
            // Drop any inserted book/chapters so a failed parse leaves no row behind.
            context.rollback()
            continuation.yield(
                update(
                    id: fileID,
                    fileName: fileName,
                    phase: .failed,
                    message: Self.readerMessage(for: error)
                )
            )
        }
    }

    private func update(
        id: UUID,
        fileName: String,
        phase: ImportUpdate.Phase,
        bookID: UUID? = nil,
        title: String? = nil,
        message: String? = nil,
        isDuplicate: Bool = false,
        pageCount: Int = 0,
        removedLineCount: Int = 0,
        removedLineExamples: [String] = [],
        chapterCount: Int = 0
    ) -> ImportUpdate {
        ImportUpdate(
            id: id,
            fileName: fileName,
            phase: phase,
            bookID: bookID,
            title: title,
            message: message,
            isDuplicate: isDuplicate,
            pageCount: pageCount,
            removedLineCount: removedLineCount,
            removedLineExamples: removedLineExamples,
            chapterCount: chapterCount
        )
    }

    private struct Parsed {
        let document: BookDocument
        let title: String
        let author: String?
        let language: String?
        let cover: Data?
        var report = PdfImportReport()
    }

    private static let supportedFormats: Set<String> = ["epub", "txt", "fb2", "pdf"]

    private static func parse(fileAt directory: URL, format: String, bookID: UUID, fallbackTitle: String) throws -> Parsed {
        let source = directory.appendingPathComponent("source.\(format)")
        let data = try Data(contentsOf: source, options: .mappedIfSafe)

        switch format {
        case "txt":
            return Parsed(
                document: TxtImporter.parse(data: data, bookID: bookID, title: fallbackTitle),
                title: fallbackTitle,
                author: nil,
                language: nil,
                cover: nil
            )
        case "epub":
            let imported = try EpubImporter.parse(data: data, bookID: bookID, fallbackTitle: fallbackTitle)
            return Parsed(
                document: imported.document,
                title: imported.metadata.title ?? fallbackTitle,
                author: imported.metadata.creator,
                language: imported.metadata.language,
                cover: imported.cover
            )
        case "fb2":
            let imported = try Fb2Importer.parse(data: data, bookID: bookID, fallbackTitle: fallbackTitle)
            return Parsed(
                document: imported.document,
                title: imported.metadata.title ?? fallbackTitle,
                author: imported.metadata.creator,
                language: imported.metadata.language,
                cover: imported.cover
            )
        case "pdf":
            let (document, report) = try PdfImporter.parseWithReport(
                data: data,
                bookID: bookID,
                fallbackTitle: fallbackTitle
            )
            return Parsed(
                document: document,
                title: fallbackTitle,
                author: nil,
                language: nil,
                cover: nil,
                report: report
            )
        default:
            throw ImportFailure.unsupported(format)
        }
    }

    /// Re-extracts the stored source with an explicit encoding (`nil` re-detects) and
    /// returns what the new `text.json` would contain. The caller confirms the sentence
    /// count before anything is written.
    static func reextract(
        sourcePath: String,
        format: String,
        bookID: UUID,
        title: String,
        encoding: String.Encoding?
    ) throws -> BookDocument {
        // EPUB and FB2 declare their own encoding; a PDF is already decoded.
        guard format == "txt" else { throw ImportFailure.encodingUnsupported(format) }
        let data = try Data(contentsOf: URL(fileURLWithPath: sourcePath), options: .mappedIfSafe)
        return TxtImporter.parse(data: data, bookID: bookID, title: title, encoding: encoding)
    }

    private static func writeCover(_ cover: Data?, to directory: URL) throws -> URL? {
        guard let cover, !cover.isEmpty else { return nil }
        let url = directory.appendingPathComponent("cover.\(coverExtension(for: cover))")
        try cover.write(to: url, options: .atomic)
        return url
    }

    private static func coverExtension(for data: Data) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if data.starts(with: Array("GIF8".utf8)) { return "gif" }
        return "jpg"
    }

    static func chapterRow(_ chapter: BookDocument.Chapter) -> Chapter {
        Chapter(
            index: chapter.index,
            title: chapter.title,
            sentenceIDs: chapter.paragraphs.flatMap { paragraph in
                paragraph.sentences.map { "\($0.id.chapter):\($0.id.index)" }
            },
            wordCount: chapter.paragraphs.reduce(0) { $0 + wordCount(of: $1) }
        )
    }

    static func wordCount(of document: BookDocument) -> Int {
        document.chapters.reduce(0) { $0 + wordCount(of: $1) }
    }

    static func wordCount(of chapter: BookDocument.Chapter) -> Int {
        chapter.paragraphs.reduce(0) { $0 + wordCount(of: $1) }
    }

    static func wordCount(of paragraph: Paragraph) -> Int {
        paragraph.sentences.reduce(0) { total, sentence in
            total + sentence.text.split(whereSeparator: \.isWhitespace).count
        }
    }

    /// `fileSize + sha256(first 64 KB)`, the same rule the library uses for dedupe.
    private static func fingerprintID(of file: URL, size: Int64) throws -> UUID {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        let head = try handle.read(upToCount: 64 * 1024) ?? Data()

        var hasher = SHA256()
        var length = UInt64(size).bigEndian
        withUnsafeBytes(of: &length) { hasher.update(bufferPointer: $0) }
        hasher.update(data: head)

        var hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        // A content-addressed UUID keeps duplicate detection a primary-key lookup.
        hex.replaceSubrange(hex.index(hex.startIndex, offsetBy: 12)...hex.index(hex.startIndex, offsetBy: 12), with: "4")
        let variantIndex = hex.index(hex.startIndex, offsetBy: 16)
        hex.replaceSubrange(variantIndex...variantIndex, with: "8")
        let formatted = "\(hex.prefix(8))-\(hex.dropFirst(8).prefix(4))-\(hex.dropFirst(12).prefix(4))-\(hex.dropFirst(16).prefix(4))-\(hex.dropFirst(20).prefix(12))"
        guard let id = UUID(uuidString: String(formatted)) else { throw ImportFailure.unreadable }
        return id
    }

    /// Removes the staged copy and the shared parent when it becomes empty, so a
    /// failed import leaves no directory behind.
    private static func discard(_ incoming: URL) {
        try? FileManager.default.removeItem(at: incoming)
        let parent = incoming.deletingLastPathComponent()
        if (try? FileManager.default.contentsOfDirectory(atPath: parent.path))?.isEmpty == true {
            try? FileManager.default.removeItem(at: parent)
        }
    }

    private static func readerMessage(for error: Error) -> String {
        switch error {
        case ImportFailure.emptyFile:
            return "The file is empty."
        case ImportFailure.unsupported(let format):
            return "\(format.uppercased()) files are not supported. Pick an EPUB, TXT, FB2 or PDF."
        case ImportFailure.encodingUnsupported(let format):
            return "Only TXT books can be re-encoded. \(format.uppercased()) carries its own encoding."
        case ImportError.needsOCR:
            return ImportError.needsOCR.localizedDescription
        case ImportError.unreadable:
            return ImportError.unreadable.localizedDescription
        case EpubImporter.ParseError.missingContainer:
            return "This EPUB is damaged: its container could not be found."
        case EpubImporter.ParseError.drmProtected:
            return "This EPUB is protected by DRM. Import an unprotected copy."
        case EpubImporter.ParseError.missingPackage:
            return "This EPUB is damaged: its package document could not be found."
        case EpubImporter.ParseError.malformedXML:
            return "This EPUB is damaged: its XML could not be read."
        case Fb2Importer.ParseError.malformedXML:
            return "This FB2 file is not valid XML."
        default:
            let description = error.localizedDescription
            if description.contains("ZIPFoundation") || description.contains("ArchiveError") {
                return "This EPUB is damaged. Try a different copy of the file."
            }
            if description.contains("operation couldn") {
                return "This file could not be read. Try a different copy."
            }
            return description
        }
    }
}

enum ImportFailure: Error, Equatable {
    case emptyFile
    case unreadable
    case unsupported(String)
    case encodingUnsupported(String)
}
