import Foundation
import ZIPFoundation

/// EPUB 2 and 3: container → OPF → spine order → XHTML text, with nav/ncx titles and cover.
enum EpubImporter {
    struct Metadata: Equatable {
        var title: String?
        var creator: String?
        var language: String?
    }

    struct Imported {
        let document: BookDocument
        let metadata: Metadata
        let cover: Data?
    }

    struct Item {
        let id: String
        let href: String
        let mediaType: String
        let properties: String
    }

    struct ItemRef {
        let idref: String
        let linear: String?
    }

    /// `fallbackTitle` is used when the OPF has no `dc:title` (usually the filename).
    static func parse(data: Data, bookID: UUID, fallbackTitle: String) throws -> Imported {
        let archive = try Archive(data: data, accessMode: .read)
        guard archive["META-INF/encryption.xml"] == nil else {
            throw ParseError.drmProtected
        }

        guard let containerXML = string(archive, "META-INF/container.xml") else {
            throw ParseError.missingContainer
        }
        let container = ContainerParser()
        try parseXML(containerXML, with: container)
        guard let rootfile = container.rootfile, let opfXML = string(archive, rootfile) else {
            throw ParseError.missingPackage
        }

        let package = PackageParser()
        try parseXML(opfXML, with: package)
        let opfDirectory = (rootfile as NSString).deletingLastPathComponent

        var titles: [String: String] = [:]
        let ncxItem = package.items.first(where: { $0.mediaType == "application/x-dtbncx+xml" })
            ?? package.items.first(where: { $0.id == package.spineToc })
        if let ncx = ncxItem {
            let ncxPath = resolve(ncx.href, relativeTo: opfDirectory)
            if let ncxXML = string(archive, ncxPath) {
                let parser = NCXParser()
                try parseXML(ncxXML, with: parser)
                let ncxDirectory = (ncxPath as NSString).deletingLastPathComponent
                for (src, title) in parser.titles {
                    let target = src.split(separator: "#").first.map(String.init) ?? src
                    titles[resolve(target, relativeTo: ncxDirectory)] = title
                }
            }
        }
        if let nav = package.items.first(where: { hasToken($0.properties, "nav") }) {
            let navPath = resolve(nav.href, relativeTo: opfDirectory)
            if let navHTML = string(archive, navPath) {
                // Nav titles win over ncx when both exist.
                let navDirectory = (navPath as NSString).deletingLastPathComponent
                for (href, title) in HTMLTextExtractor.tocLinks(from: navHTML) {
                    titles[resolve(href, relativeTo: navDirectory)] = title
                }
            }
        }

        var chapters: [BookDocument.Chapter] = []
        for itemRef in package.spine {
            if let linear = itemRef.linear, linear.lowercased() == "no" { continue }
            guard let item = package.items.first(where: { $0.id == itemRef.idref }) else { continue }
            let path = resolve(item.href, relativeTo: opfDirectory)
            guard let html = string(archive, path) else { continue }

            var sentenceIndex = 0
            let paragraphs = HTMLTextExtractor.paragraphs(from: html).map { paragraph in
                let sentences = TxtImporter.sentences(
                    in: paragraph,
                    bookID: bookID,
                    chapter: chapters.count,
                    startingAt: sentenceIndex
                )
                sentenceIndex += sentences.count
                return Paragraph(sentences: sentences)
            }
            chapters.append(
                BookDocument.Chapter(
                    index: chapters.count,
                    title: titles[path] ?? HTMLTextExtractor.firstHeading(from: html),
                    paragraphs: paragraphs
                )
            )
        }

        let coverID = package.coverMeta
        let coverItem = package.items.first { hasToken($0.properties, "cover-image") }
            ?? coverID.flatMap { id in
                package.items.first { $0.id == id } ?? package.items.first { $0.href == id }
            }
        let cover = coverItem.flatMap { item in
            entryData(archive, resolve(item.href, relativeTo: opfDirectory))
        }

        return Imported(
            document: BookDocument(chapters: chapters),
            metadata: Metadata(
                title: package.title ?? fallbackTitle,
                creator: package.creator,
                language: package.language
            ),
            cover: cover
        )
    }

    enum ParseError: Error {
        case missingContainer
        case missingPackage
        case malformedXML
        case drmProtected
    }

    // MARK: - Archive helpers

    private static func entryData(_ archive: Archive, _ path: String) -> Data? {
        guard let entry = archive[path] else { return nil }
        var result = Data()
        do {
            try archive.extract(entry) { result.append($0) }
        } catch {
            return nil
        }
        return result
    }

    private static func string(_ archive: Archive, _ path: String) -> String? {
        entryData(archive, path).flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func parseXML(_ xml: String, with delegate: XMLParserDelegate) throws {
        let parser = XMLParser(data: Data(xml.utf8))
        parser.delegate = delegate
        guard parser.parse() else { throw parser.parserError ?? ParseError.malformedXML }
    }

    /// OPF hrefs are relative to the OPF directory and may contain `.`/`..` and escapes.
    private static func resolve(_ href: String, relativeTo directory: String) -> String {
        let decoded = href.removingPercentEncoding ?? href
        var components: [String] = []
        for component in (directory + "/" + decoded).split(separator: "/") {
            switch component {
            case ".": continue
            case "..": if !components.isEmpty { components.removeLast() }
            default: components.append(String(component))
            }
        }
        return components.joined(separator: "/")
    }

    private static func hasToken(_ list: String, _ token: String) -> Bool {
        list.split(whereSeparator: \.isWhitespace).contains { $0.lowercased() == token }
    }
}

// MARK: - OPF and container

private final class ContainerParser: NSObject, XMLParserDelegate {
    var rootfile: String?

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        if elementName.split(separator: ":").last?.lowercased() == "rootfile" {
            rootfile = attributes["full-path"]
        }
    }
}

private final class PackageParser: NSObject, XMLParserDelegate {
    var items: [EpubImporter.Item] = []
    var spine: [EpubImporter.ItemRef] = []
    var spineToc: String?
    var coverMeta: String?
    var title: String?
    var creator: String?
    var language: String?

    private var capturing: String?
    private var buffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        switch localName(elementName) {
        case "item":
            items.append(
                EpubImporter.Item(
                    id: attributes["id"] ?? "",
                    href: attributes["href"] ?? "",
                    mediaType: attributes["media-type"] ?? "",
                    properties: attributes["properties"] ?? ""
                )
            )
        case "itemref":
            spine.append(EpubImporter.ItemRef(idref: attributes["idref"] ?? "", linear: attributes["linear"]))
        case "spine":
            spineToc = attributes["toc"]
        case "meta":
            if attributes["name"]?.lowercased() == "cover" { coverMeta = attributes["content"] }
        case "title", "creator", "language":
            capturing = localName(elementName)
            buffer = ""
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard capturing != nil else { return }
        buffer += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        let name = localName(elementName)
        guard name == capturing else { return }
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "title": title = text.isEmpty ? title : text
        case "creator": creator = creator ?? (text.isEmpty ? nil : text)
        case "language": language = text.isEmpty ? language : text
        default: break
        }
        capturing = nil
    }

    private func localName(_ element: String) -> String {
        element.split(separator: ":").last.map { $0.lowercased() } ?? element.lowercased()
    }
}

// MARK: - EPUB 2 NCX

private final class NCXParser: NSObject, XMLParserDelegate {
    var titles: [String: String] = [:]

    private var label: String?
    private var collecting = false
    private var buffer = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?,
        attributes: [String: String] = [:]
    ) {
        switch elementName.split(separator: ":").last?.lowercased() {
        case "text":
            collecting = true
            buffer = ""
        case "content":
            if let src = attributes["src"], let label, !src.isEmpty { titles[src] = label }
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard collecting else { return }
        buffer += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName: String?
    ) {
        guard elementName.split(separator: ":").last?.lowercased() == "text" else { return }
        collecting = false
        let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { label = text }
    }
}
