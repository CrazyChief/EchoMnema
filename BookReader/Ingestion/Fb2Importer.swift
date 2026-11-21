import Foundation

/// FictionBook 2: body → nested sections flattened into chapters, with only the
/// referenced cover binary decoded (inline images can be tens of megabytes).
enum Fb2Importer {
    struct Metadata: Equatable {
        var title: String?
        var creator: String?
        var language: String?
    }

    struct Imported {
        let document: BookDocument
        let metadata: Metadata
        let cover: Data?
        /// Set when `coverDirectory` was passed and the cover binary decoded.
        let coverURL: URL?
    }

    enum ParseError: Error {
        case malformedXML
    }

    /// `coverDirectory`, when given, receives the decoded cover as `cover.png`/`cover.jpg`.
    static func parse(
        data: Data,
        bookID: UUID,
        fallbackTitle: String,
        coverDirectory: URL? = nil
    ) throws -> Imported {
        let delegate = Parser()

        let parser = XMLParser(data: xmlData(from: data))
        parser.delegate = delegate
        guard parser.parse() else { throw parser.parserError ?? ParseError.malformedXML }

        let chapters = delegate.chapters.enumerated().map { index, chapter in
            var sentenceIndex = 0
            let paragraphs = chapter.paragraphs.map { paragraph in
                let sentences = TxtImporter.sentences(
                    in: paragraph,
                    bookID: bookID,
                    chapter: index,
                    startingAt: sentenceIndex
                )
                sentenceIndex += sentences.count
                return Paragraph(sentences: sentences)
            }
            return BookDocument.Chapter(index: index, title: chapter.title, paragraphs: paragraphs)
        }
        let document = BookDocument(
            chapters: chapters.isEmpty
                ? [BookDocument.Chapter(index: 0, title: fallbackTitle, paragraphs: [])]
                : chapters
        )

        var coverURL: URL?
        if let cover = delegate.cover, let coverDirectory {
            let url = coverDirectory.appendingPathComponent("cover.\(coverFileExtension(for: cover, type: delegate.coverType))")
            try FileManager.default.createDirectory(at: coverDirectory, withIntermediateDirectories: true)
            try cover.write(to: url, options: .atomic)
            coverURL = url
        }

        return Imported(
            document: document,
            metadata: Metadata(
                title: delegate.bookTitle ?? fallbackTitle,
                creator: delegate.creator,
                language: delegate.language
            ),
            cover: delegate.cover,
            coverURL: coverURL
        )
    }

    /// XMLParser honours the declaration, but windows-1251 support varies; the detector
    /// gives the same answer the rest of the app uses. UTF-8 data is parsed as-is so a
    /// big book is never copied into a second buffer.
    private static func xmlData(from data: Data) -> Data {
        if let declared = declaredEncoding(in: data) {
            let utf8Names: Set<String> = ["utf-8", "utf8", "us-ascii", "ascii"]
            guard !utf8Names.contains(declared) else { return data }
            // shortcut: non-UTF-8 books are transcoded whole, so a cp1251 book with
            // 20 MB of inline images holds two copies. Upgrade to a streaming decoder
            // that accepts CP1251 if such books matter.
            let (text, _) = EncodingDetector.decode(data)
            return Data(rewritingDeclaration(text).utf8)
        }
        if String(data: data, encoding: .utf8) != nil { return data }
        let (text, _) = EncodingDetector.decode(data)
        return Data(rewritingDeclaration(text).utf8)
    }

    /// After transcoding, the bytes are UTF-8 but the declaration may still name the old
    /// encoding, which XMLParser would then apply to UTF-8 bytes (mojibake).
    private static func rewritingDeclaration(_ text: String) -> String {
        let head = text.prefix(256)
        guard let range = head.range(
            of: #"encoding\s*=\s*["'][^"']*["']"#,
            options: [.regularExpression, .caseInsensitive]
        ) else { return text }
        return text.replacingCharacters(in: range, with: "encoding=\"utf-8\"")
    }

    private static func declaredEncoding(in data: Data) -> String? {
        let head = String(decoding: data.prefix(200), as: UTF8.self).lowercased()
        guard let range = head.range(of: "encoding=") else { return nil }
        let rest = head[range.upperBound...]
        guard let quote = rest.first, quote == "\"" || quote == "'" else { return nil }
        return String(rest.dropFirst().prefix { $0 != quote })
    }

    private static func coverFileExtension(for data: Data, type: String?) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if data.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        return type?.lowercased().contains("png") == true ? "png" : "jpg"
    }
}

// MARK: - Streaming parser

private final class Parser: NSObject, XMLParserDelegate {
    struct Chapter {
        var title: String?
        var paragraphs: [String] = []
    }

    private struct Section {
        var title: String?
        var chapterIndex: Int?
    }

    var chapters: [Chapter] = []
    var bookTitle: String?
    var creator: String?
    var language: String?
    var cover: Data?
    var coverType: String?

    private var elementStack: [String] = []
    private var inBody = false
    private var titleInfoDepth = 0
    private var inTitle = 0
    /// A `<title>` inside a poem or epigraph is content, not a chapter heading.
    private var structuralTitle = false
    private var inCoverpage = false
    private var coverID: String?
    private var bodyTitle: String?
    private var bodyChapterIndex: Int?
    private var sections: [Section] = []

    private var capture: String?
    private var captureBuffer = ""
    private var titleParts: [String] = []
    private var paragraphActive = false
    private var paragraphBuffer = ""

    private var binaryID: String?
    private var binaryType: String?
    /// Non-nil only for the cover binary; every other `<binary>` body is dropped.
    private var binaryBuffer: Data?

    // MARK: XMLParserDelegate

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        let name = localName(elementName)
        let parent = elementStack.last
        elementStack.append(name)

        switch name {
        case "title-info":
            titleInfoDepth += 1
        case "book-title", "first-name", "last-name", "lang":
            guard titleInfoDepth > 0 else { break }
            capture = name
            captureBuffer = ""
        case "coverpage":
            inCoverpage = true
        case "image" where inCoverpage:
            if coverID == nil {
                coverID = attributes.first { localName($0.key) == "href" }?.value
                    .trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespaces))
            }
        case "body":
            inBody = true
        case "section" where inBody:
            sections.append(Section())
        case "title" where inBody:
            inTitle += 1
            if inTitle == 1 {
                titleParts = []
                structuralTitle = parent == "section" || parent == "body"
            }
        case "p" where inBody:
            paragraphActive = true
            paragraphBuffer = ""
        case "binary":
            binaryID = attributes["id"]
            binaryType = attributes["content-type"]
            // The cover is known before any binary: description precedes body.
            binaryBuffer = binaryID != nil && binaryID == coverID ? Data() : nil
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if let capture {
            captureBuffer += string
        }
        if paragraphActive {
            paragraphBuffer += string
        }
        if binaryBuffer != nil {
            binaryBuffer?.append(contentsOf: string.utf8)
        }
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard binaryBuffer != nil else { return }
        binaryBuffer?.append(CDATABlock)
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        let name = localName(elementName)
        if !elementStack.isEmpty { elementStack.removeLast() }

        switch name {
        case "title-info":
            titleInfoDepth = max(0, titleInfoDepth - 1)
        case "book-title", "first-name", "last-name", "lang":
            guard name == capture else { break }
            let text = normalize(captureBuffer)
            if !text.isEmpty {
                switch name {
                case "book-title": bookTitle = text
                case "first-name": creator = text
                case "last-name": creator = creator.map { "\($0) \(text)" } ?? text
                case "lang": language = text
                default: break
                }
            }
            capture = nil
        case "coverpage":
            inCoverpage = false
        case "section" where inBody:
            if !sections.isEmpty { sections.removeLast() }
        case "title" where inBody:
            inTitle = max(0, inTitle - 1)
            guard inTitle == 0 else { break }
            let text = normalize(titleParts.joined(separator: " "))
            guard structuralTitle, !text.isEmpty else { break }
            if sections.isEmpty {
                if bodyTitle == nil { bodyTitle = text }
            } else {
                // Ancestors already carry their titles; the current one joins the path.
                let ancestors = sections.compactMap(\.title)
                sections[sections.count - 1].title = text
                sections[sections.count - 1].chapterIndex = chapters.count
                chapters.append(Chapter(title: (ancestors + [text]).joined(separator: " > ")))
            }
        case "p" where inBody:
            defer {
                paragraphActive = false
                paragraphBuffer = ""
            }
            let text = normalize(paragraphBuffer)
            guard !text.isEmpty else { break }
            if inTitle > 0 {
                titleParts.append(text)
            } else {
                appendParagraph(text)
            }
        case "binary":
            if let binaryBuffer, let data = Data(base64Encoded: binaryBuffer, options: .ignoreUnknownCharacters),
               !data.isEmpty {
                cover = data
                coverType = binaryType
            }
            binaryBuffer = nil
            binaryID = nil
            binaryType = nil
        default:
            break
        }
    }

    // MARK: - Chapters

    private func appendParagraph(_ text: String) {
        if let index = sections.last(where: { $0.chapterIndex != nil })?.chapterIndex {
            chapters[index].paragraphs.append(text)
            return
        }
        if let index = bodyChapterIndex {
            chapters[index].paragraphs.append(text)
            return
        }
        bodyChapterIndex = chapters.count
        chapters.append(Chapter(title: bodyTitle))
    }

    // MARK: - Helpers

    private func normalize(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func localName(_ element: String) -> String {
        (element.split(separator: ":").last.map(String.init) ?? element).lowercased()
    }
}
