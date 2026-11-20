import Foundation
import Testing
@testable import BookReader

@Suite("EncodingDetector")
struct EncodingDetectorTests {
    private final class BundleToken {}

    private func fixtureData(_ name: String) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let url = bundle.url(forResource: name, withExtension: "txt")
            ?? bundle.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures/encoding")
        return try Data(contentsOf: #require(url))
    }

    private let ukrainian = "Привіт, світе! Це українська книжка. Читай із задоволенням. Hello, world.\n"
    private let russian = "Привет, мир! Это русская книжка. Читай с удовольствием. Hello, world.\n"

    @Test func decodesUTF8() throws {
        let (text, encoding) = EncodingDetector.decode(try fixtureData("utf8"))
        #expect(encoding == .utf8)
        #expect(text == ukrainian)
    }

    @Test func decodesCP1251() throws {
        let (text, encoding) = EncodingDetector.decode(try fixtureData("cp1251"))
        #expect(encoding == .windowsCP1251)
        #expect(text == ukrainian)
    }

    @Test func decodesCP866() throws {
        let (text, encoding) = EncodingDetector.decode(try fixtureData("cp866"))
        #expect(encoding == EncodingDetector.cp866)
        #expect(text == russian)
    }

    @Test func decodesUTF16LEWithBOM() throws {
        let (text, encoding) = EncodingDetector.decode(try fixtureData("utf16le"))
        #expect(encoding == .utf16LittleEndian)
        #expect(text == ukrainian)
    }

    @Test func overrideWinsOverAutoDetection() throws {
        let data = try fixtureData("cp866")
        let (autoText, autoEncoding) = EncodingDetector.decode(data)
        #expect(autoEncoding == EncodingDetector.cp866)

        let (forcedText, forcedEncoding) = EncodingDetector.decode(data, override: .windowsCP1251)
        #expect(forcedEncoding == .windowsCP1251)
        #expect(forcedText == String(data: data, encoding: .windowsCP1251))
        #expect(forcedText != autoText)
    }
}
