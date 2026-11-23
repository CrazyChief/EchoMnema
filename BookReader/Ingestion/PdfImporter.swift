import Foundation
import PDFKit

/// Errors an importer reports to the UI, phrased for the reader rather than the developer.
enum ImportError: Error, Equatable {
    case needsOCR
    case unreadable
}

extension ImportError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .needsOCR:
            "This PDF looks scanned. Importing it needs OCR, which is not available yet."
        case .unreadable:
            "This file is not a readable PDF."
        }
    }
}

/// PDF text: one paragraph per page. Scanned pages are refused instead of importing an empty book.
enum PdfImporter {
    static func parse(data: Data, bookID: UUID, fallbackTitle: String) throws -> BookDocument {
        guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
            throw ImportError.unreadable
        }
        let pageTexts = (0..<pdf.pageCount).map { pdf.page(at: $0)?.string ?? "" }

        let sparsePages = pageTexts.filter { nonWhitespaceCount($0) < 20 }.count
        guard Double(sparsePages) / Double(pageTexts.count) <= 0.8 else {
            throw ImportError.needsOCR
        }

        let pageLines = pageTexts.map { $0.components(separatedBy: .newlines) }
        let repeated = repeatedLines(in: pageLines)

        let pageBodies = pageLines.map { lines in
            TxtImporter.joiningLines(
                lines.filter { !repeated.contains(normalised($0)) },
                separator: " "
            )
        }

        var texts: [String] = []
        for text in pageBodies where !text.isEmpty {
            // A wrapped word can straddle a page break: merge the two pages'
            // text into one paragraph instead of leaving a hyphen and a gap.
            if let previous = texts.last,
               let last = previous.last,
               TxtImporter.isLineBreakHyphen(last),
               let first = text.first,
               first.isLowercase {
                texts[texts.count - 1].removeLast()
                texts[texts.count - 1] += text
            } else {
                texts.append(text)
            }
        }

        var paragraphs: [Paragraph] = []
        var sentenceIndex = 0
        for text in texts {
            let sentences = TxtImporter.sentences(
                in: text,
                bookID: bookID,
                chapter: 0,
                startingAt: sentenceIndex
            )
            guard !sentences.isEmpty else { continue }
            sentenceIndex += sentences.count
            paragraphs.append(Paragraph(sentences: sentences))
        }

        return BookDocument(
            chapters: [BookDocument.Chapter(index: 0, title: fallbackTitle, paragraphs: paragraphs)]
        )
    }

    private static func nonWhitespaceCount(_ text: String) -> Int {
        text.reduce(0) { count, character in character.isWhitespace ? count : count + 1 }
    }

    /// A line on more than 60 % of pages is a running header or footer. Requires at least
    /// three pages, otherwise a single-page document would drop every line of its own body.
    private static func repeatedLines(in pages: [[String]]) -> Set<String> {
        guard pages.count >= 3 else { return [] }

        var pagesPerLine: [String: Int] = [:]
        for lines in pages {
            for line in Set(lines.map(normalised)) where !line.isEmpty {
                pagesPerLine[line, default: 0] += 1
            }
        }

        let threshold = 0.6 * Double(pages.count)
        return Set(pagesPerLine.filter { Double($0.value) > threshold }.keys)
    }

    private static func normalised(_ line: String) -> String {
        line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
