import Foundation
import Testing
import UIKit
import ZIPFoundation
@testable import BookReader

@Suite("EpubImporter")
struct EpubImporterTests {
    private final class BundleToken {}

    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000012")!

    private func fixtureData(_ name: String) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: name, withExtension: "epub", subdirectory: "Fixtures/epub")
            ?? bundle.url(forResource: name, withExtension: "epub")
        return try Data(contentsOf: #require(url))
    }

    private func allSentences(_ document: BookDocument) -> [String] {
        document.chapters.flatMap { $0.paragraphs.flatMap { $0.sentences.map(\.text) } }
    }

    // MARK: - EPUB 2

    @Test func epub2FollowsSpineOrderNotFileNames() throws {
        let imported = try EpubImporter.parse(
            data: try fixtureData("epub2"),
            bookID: bookID,
            fallbackTitle: "epub2"
        )

        // Spine is ch09, ch01, ch02; sorting by filename would give ch01, ch02, ch09.
        #expect(imported.document.chapters.count == 3)
        #expect(imported.document.chapters.map(\.title) == ["Розділ дев'ятий", "Розділ перший", "Розділ другий"])
        #expect(imported.document.chapters[0].paragraphs.last?.sentences[0].text == "Дев'ятий розділ стоїть першим у spine.")
        #expect(imported.document.chapters[1].paragraphs.contains { $0.sentences.map(\.text).contains("Реве та стогне Дніпр широкий.") })
    }

    @Test func epub2ParsesMetadataAndCover() throws {
        let imported = try EpubImporter.parse(
            data: try fixtureData("epub2"),
            bookID: bookID,
            fallbackTitle: "epub2"
        )

        #expect(imported.metadata.title == "Кобзар")
        #expect(imported.metadata.creator == "Тарас Шевченко")
        #expect(imported.metadata.language == "uk")
        #expect(isValidImage(imported.cover))
    }

    @Test func epubSentenceIDsAreUniqueAcrossParagraphs() throws {
        let imported = try EpubImporter.parse(
            data: try fixtureData("epub2"),
            bookID: bookID,
            fallbackTitle: "epub2"
        )

        for chapter in imported.document.chapters {
            let ids = chapter.paragraphs.flatMap { $0.sentences.map(\.id) }
            #expect(Set(ids).count == ids.count)
        }
    }

    // MARK: - EPUB 3

    @Test func epub3UsesNavTitlesAndSkipsNonLinearItems() throws {
        let imported = try EpubImporter.parse(
            data: try fixtureData("epub3"),
            bookID: bookID,
            fallbackTitle: "epub3"
        )

        #expect(imported.document.chapters.count == 3)
        #expect(imported.document.chapters.map(\.title) == ["Chapter Two", "Chapter One", "Heading Three"])
        #expect(!allSentences(imported.document).contains { $0.contains("non-linear") })
    }

    @Test func epub3ParsesMetadataAndCover() throws {
        let imported = try EpubImporter.parse(
            data: try fixtureData("epub3"),
            bookID: bookID,
            fallbackTitle: "epub3"
        )

        #expect(imported.metadata.title == "Moby Dick")
        #expect(imported.metadata.creator == "Herman Melville")
        #expect(imported.metadata.language == "en")
        #expect(isValidImage(imported.cover))
    }

    // MARK: - Text

    @Test func noMarkupSurvivesInEitherBook() throws {
        for name in ["epub2", "epub3"] {
            let imported = try EpubImporter.parse(
                data: try fixtureData(name),
                bookID: bookID,
                fallbackTitle: name
            )
            for sentence in allSentences(imported.document) {
                #expect(!sentence.contains("<"), "\(name): \(sentence)")
                #expect(!sentence.contains("&amp;"), "\(name): \(sentence)")
                #expect(!sentence.contains("&mdash;"), "\(name): \(sentence)")
                #expect(!sentence.contains("НЕ ЧИТАТИ"), "\(name): \(sentence)")
            }
        }
    }

    @Test func decodesEntitiesAndDropsInlineTags() throws {        let imported = try EpubImporter.parse(
            data: try fixtureData("epub2"),
            bookID: bookID,
            fallbackTitle: "epub2"
        )
        let text = allSentences(imported.document).joined(separator: " ")

        #expect(text.contains("Сердитий вітер завива & гне верби."))
        #expect(text.contains("Реве та стогне Дніпр широкий."))
        #expect(!text.contains("color: red"))
    }

    @Test func encodedTextJSONHasNoMarkup() throws {
        for name in ["epub2", "epub3"] {
            let imported = try EpubImporter.parse(
                data: try fixtureData(name),
                bookID: bookID,
                fallbackTitle: name
            )
            let json = try JSONEncoder().encode(imported.document)
            let text = String(decoding: json, as: UTF8.self)

            // This is the persisted `text.json`; `grep '<'` must find nothing.
            #expect(!text.contains("<"), "\(name) encoded markup")
            #expect(text.contains("\"chapters\""))
        }
    }

    // MARK: - Robustness

    @Test func rejectsDataThatIsNotAZip() {
        #expect(throws: (any Error).self) {
            try EpubImporter.parse(data: Data("not a zip".utf8), bookID: bookID, fallbackTitle: "bad")
        }
    }

    @Test func rejectsDrmProtectedArchiveBeforeParsing() throws {
        let archive = try Archive(accessMode: .create)
        try addFile(to: archive, path: "META-INF/encryption.xml", contents: "<encryption/>")
        let data = try #require(archive.data)

        #expect(throws: EpubImporter.ParseError.drmProtected) {
            try EpubImporter.parse(data: data, bookID: bookID, fallbackTitle: "drm")
        }
    }

    private func addFile(to archive: Archive, path: String, contents: String) throws {
        let data = Data(contents.utf8)
        try archive.addEntry(
            with: path,
            type: .file,
            uncompressedSize: Int64(data.count),
            compressionMethod: .deflate
        ) { position, size in
            data.subdata(in: Int(position)..<Int(position) + size)
        }
    }

    private func isValidImage(_ data: Data?) -> Bool {
        guard let data, let image = UIImage(data: data) else { return false }
        return image.size.width > 0 && image.size.height > 0
    }
}

@Suite("HTMLTextExtractor")
struct HTMLTextExtractorTests {
    @Test func splitsBlockTagsIntoParagraphs() {
        let html = """
        <html><head><title>Ignored</title><style>p { color: red }</style></head>
        <body><p>A &amp; B</p><div>C<br/>D</div><h1>Heading</h1><script>var x = "<p>no</p>";</script></body></html>
        """

        #expect(HTMLTextExtractor.paragraphs(from: html) == ["A & B", "C", "D", "Heading"])
        #expect(HTMLTextExtractor.firstHeading(from: html) == "Heading")
    }

    @Test func decodesNumericAndNamedEntities() {
        let html = "<p>&lt;tag&gt; &#8212; &nbsp;done</p>"

        #expect(HTMLTextExtractor.paragraphs(from: html) == ["<tag> — done"])
    }

    @Test func collapsesWhitespaceAndSkipsComments() {
        let html = "<p>one\n\t two   three</p><!-- hidden --><p> four </p>"

        #expect(HTMLTextExtractor.paragraphs(from: html) == ["one two three", "four"])
    }

    @Test func navLinksIgnoreFragmentsAndInlineMarkup() {
        let html = """
        <nav epub:type="landmarks"><ol><li><a href="cover.xhtml">Cover</a></li></ol></nav>
        <nav epub:type="toc"><ol>
          <li><a href="ch1.xhtml#start">Chapter <em>One</em></a></li>
        </ol></nav>
        """

        let links = HTMLTextExtractor.tocLinks(from: html)

        #expect(links["ch1.xhtml"] == "Chapter One")
        #expect(links["cover.xhtml"] == nil)
    }
}
