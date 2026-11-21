import Foundation
import Testing
import UIKit
@testable import BookReader

@Suite("Fb2Importer")
struct Fb2ImporterTests {
    private final class BundleToken {}

    private let bookID = UUID(uuidString: "00000000-0000-0000-0000-000000000013")!

    private func fixtureData(_ name: String) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: name, withExtension: "fb2", subdirectory: "Fixtures/fb2")
            ?? bundle.url(forResource: name, withExtension: "fb2")
        return try Data(contentsOf: #require(url))
    }

    private func allSentences(_ document: BookDocument) -> [String] {
        document.chapters.flatMap { $0.paragraphs.flatMap { $0.sentences.map(\.text) } }
    }

    @Test func fb2SentenceIDsAreUniqueAcrossParagraphs() throws {
        let imported = try Fb2Importer.parse(
            data: try fixtureData("utf8"),
            bookID: bookID,
            fallbackTitle: "utf8"
        )

        for chapter in imported.document.chapters {
            let ids = chapter.paragraphs.flatMap { $0.sentences.map(\.id) }
            #expect(Set(ids).count == ids.count)
        }
    }

    // MARK: - UTF-8 book

    @Test func flattensNestedSectionsIntoParentTitles() throws {
        let imported = try Fb2Importer.parse(
            data: try fixtureData("utf8"),
            bookID: bookID,
            fallbackTitle: "utf8"
        )

        #expect(imported.document.chapters.map(\.title) == ["Розділ перший", "Розділ перший > Пісня", "Розділ другий"])
        #expect(imported.document.chapters.map(\.paragraphs.count) == [4, 1, 1])
    }

    @Test func keepsBodyParagraphsFromEpigraphPoemAndCite() throws {
        let imported = try Fb2Importer.parse(
            data: try fixtureData("utf8"),
            bookID: bookID,
            fallbackTitle: "utf8"
        )

        let first = imported.document.chapters[0].paragraphs
            .flatMap { $0.sentences.map(\.text) }

        #expect(first == [
            "І чужому научайтесь, й свого не цурайтесь.",
            "Реве та стогне Дніпр широкий.",
            "Серце в'яне, нудить світом.",
            "Наша дума, наша пісня не вмре, не загине."
        ])
        // The poem title is content, not a chapter.
        #expect(imported.document.chapters[1].title == "Розділ перший > Пісня")
        #expect(!allSentences(imported.document).contains("Думи мої"))
    }

    @Test func parsesMetadataAndCoverBinary() throws {
        let imported = try Fb2Importer.parse(
            data: try fixtureData("utf8"),
            bookID: bookID,
            fallbackTitle: "utf8"
        )

        #expect(imported.metadata.title == "Кобзар")
        #expect(imported.metadata.creator == "Тарас Шевченко")
        #expect(imported.metadata.language == "uk")
        #expect(isValidImage(imported.cover))
        #expect(imported.coverURL == nil)
    }

    @Test func writesOnlyTheCoverToDisk() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let imported = try Fb2Importer.parse(
            data: try fixtureData("utf8"),
            bookID: bookID,
            fallbackTitle: "utf8",
            coverDirectory: directory
        )

        let url = try #require(imported.coverURL)
        #expect(url.lastPathComponent == "cover.png")
        #expect(isValidImage(try Data(contentsOf: url)))
        // The non-cover binary is not base64 at all; parsing proves it was never decoded.
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["cover.png"])
    }

    // MARK: - windows-1251 book

    @Test func cp1251ImportsWithoutMojibake() throws {
        let imported = try Fb2Importer.parse(
            data: try fixtureData("cp1251"),
            bookID: bookID,
            fallbackTitle: "cp1251"
        )

        let sentences = allSentences(imported.document)
        #expect(imported.document.chapters.map(\.title) == ["Розділ перший", "Розділ другий"])
        #expect(sentences.first == "Іван і Марічка йшли понад Черемошем.")
        #expect(sentences.contains("Зима засипала гори білим снігом."))
        #expect(!sentences.joined().contains("\u{FFFD}"))
        #expect(imported.metadata.title == "Тіні забутих предків")
        #expect(imported.metadata.creator == "Михайло Коцюбинський")
        #expect(imported.cover == nil)
    }

    // MARK: - Memory

    @Test func twentyMegabytesOfInlineImagesStaysUnderBudget() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("fb2")
        defer { try? FileManager.default.removeItem(at: url) }
        try writeLargeFixture(to: url, inlineImageBytes: 20 * 1024 * 1024)

        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let baseline = Self.physFootprint()
        let sampler = PeakSampler()
        sampler.start()

        let imported = try Fb2Importer.parse(data: data, bookID: bookID, fallbackTitle: "large")

        sampler.stop()
        let peak = sampler.peak

        #expect(imported.document.chapters.count == 1)
        #expect(imported.cover == nil)
        let fixtureSize = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
        #expect(fixtureSize > 20 * 1024 * 1024)
        // BookReaderTests already holds ~20 MB of mapped fixture in this process.
        #expect(peak - baseline < 60 * 1024 * 1024, "peak grew by \((peak - baseline) / 1024 / 1024) MB")
        print("FB2 memory: fixture \(fixtureSize / 1024 / 1024) MB, growth \((peak - baseline) / 1024 / 1024) MB")
    }

    /// Writes 20 MB of base64 `<binary>` bodies without ever holding them in memory.
    private func writeLargeFixture(to url: URL, inlineImageBytes: Int) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }

        func write(_ string: String) {
            handle.write(Data(string.utf8))
        }

        write("""
        <?xml version="1.0" encoding="utf-8"?>
        <FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0">
        <description><title-info><book-title>Large</book-title></title-info></description>
        <body><section><title><p>One</p></title><p>Text.</p></section></body>

        """)
        let chunk = String(repeating: "A", count: 1_000_000)
        let chunkCount = (inlineImageBytes + chunk.utf8.count - 1) / chunk.utf8.count
        for index in 0..<chunkCount {
            write("<binary id=\"img\(index)\" content-type=\"image/jpeg\">")
            write(chunk)
            write("</binary>\n")
        }
        write("</FictionBook>")
    }

    private static func physFootprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int(info.phys_footprint) : 0
    }

    private final class PeakSampler {
        private let lock = NSLock()
        private var running = false
        private var storedPeak = 0

        var peak: Int {
            lock.lock()
            defer { lock.unlock() }
            return storedPeak
        }

        func start() {
            running = true
            Thread.detachNewThread { [self] in
                while running {
                    let value = Fb2ImporterTests.physFootprint()
                    lock.lock()
                    storedPeak = max(storedPeak, value)
                    lock.unlock()
                    usleep(5_000)
                }
            }
        }

        func stop() {
            lock.lock()
            running = false
            lock.unlock()
        }
    }

    private func isValidImage(_ data: Data?) -> Bool {
        guard let data, let image = UIImage(data: data) else { return false }
        return image.size.width > 0 && image.size.height > 0
    }
}
