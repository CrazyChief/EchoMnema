import Foundation
import PDFKit
import UIKit

/// One detected chapter heading and the 0-based page it starts on.
struct PdfChapterStart: Equatable {
    let page: Int
    let title: String
}

/// Finds a PDF's real chapter starts: the document outline first, a page-heading
/// heuristic second. Returns an empty list when the file has no usable structure.
enum PdfChapterDetector {
    static func detect(in pdf: PDFDocument) -> [PdfChapterStart] {
        let outline = outlineChapters(in: pdf)
        return outline.isEmpty ? heuristicChapters(in: pdf) : outline
    }

    /// Flattens the outline in reading order, resolving each destination to its page.
    /// The first titled entry that lands on a page wins; later entries on that page are
    /// subsections, not chapter starts.
    static func outlineChapters(in pdf: PDFDocument) -> [PdfChapterStart] {
        guard let root = pdf.outlineRoot else { return [] }

        var flat: [PdfChapterStart] = []
        func walk(_ item: PDFOutline) {
            if let start = chapterStart(for: item, in: pdf) {
                flat.append(start)
            }
            for index in 0..<item.numberOfChildren {
                if let child = item.child(at: index) {
                    walk(child)
                }
            }
        }
        for index in 0..<root.numberOfChildren {
            if let child = root.child(at: index) {
                walk(child)
            }
        }

        var seenPages = Set<Int>()
        return flat
            .filter { seenPages.insert($0.page).inserted }
            .sorted { $0.page < $1.page }
    }

    /// A page starts a chapter when its first body line is short, unpunctuated, bold
    /// or oversized, and shaped like a heading. A sentence in the middle of a page can
    /// never qualify because only the first line is read.
    static func heuristicChapters(in pdf: PDFDocument) -> [PdfChapterStart] {
        (0..<pdf.pageCount).compactMap { pageIndex in
            guard let page = pdf.page(at: pageIndex),
                  let attributed = page.attributedString,
                  let line = firstBodyLine(in: attributed)
            else { return nil }

            guard line.text.count < 80,
                  !line.text.hasSuffix("."),
                  matchesHeadingShape(line.text),
                  line.isBold || line.size > modalBodySize(in: attributed) + 0.5
            else { return nil }

            // Oversized all-caps is also how figure captions render. A bare caps line
            // needs the bold weight or display size a heading carries; a shaped title
            // may be larger only.
            guard !isAllCaps(line.text) || line.isBold || line.size >= 14 else { return nil }
            return PdfChapterStart(page: pageIndex, title: line.text)
        }
    }

    private static func chapterStart(for item: PDFOutline, in pdf: PDFDocument) -> PdfChapterStart? {
        let title = (item.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let destination = item.destination ?? (item.action as? PDFActionGoTo)?.destination
        guard let page = destination?.page else { return nil }
        let index = pdf.index(for: page)
        guard index >= 0, index < pdf.pageCount else { return nil }
        return PdfChapterStart(page: index, title: title)
    }

    private struct BodyLine {
        let text: String
        let size: CGFloat
        let isBold: Bool
    }

    private static func firstBodyLine(in attributed: NSAttributedString) -> BodyLine? {
        let string = attributed.string as NSString
        var location = 0
        while location < string.length {
            let range = string.lineRange(for: NSRange(location: location, length: 0))
            let text = string.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                let attributes = attributed.attributes(at: range.location, effectiveRange: nil)
                return bodyLine(text: text, attributes: attributes)
            }
            location = NSMaxRange(range)
        }
        return nil
    }

    private static func bodyLine(text: String, attributes: [NSAttributedString.Key: Any]) -> BodyLine {
        let font = attributes[.font] as? UIFont
        let bold = font?.fontDescriptor.symbolicTraits.contains(.traitBold) == true
            || font?.fontName.lowercased().contains("bold") == true
        return BodyLine(text: text, size: font?.pointSize ?? 0, isBold: bold)
    }

    /// The size most body lines use, ignoring short lines such as headings,
    /// captions and page numbers.
    private static func modalBodySize(in attributed: NSAttributedString) -> CGFloat {
        let string = attributed.string as NSString
        var sizes: [CGFloat] = []
        var location = 0
        while location < string.length {
            let range = string.lineRange(for: NSRange(location: location, length: 0))
            let text = string.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.count >= 20,
               let font = attributed.attributes(at: range.location, effectiveRange: nil)[.font] as? UIFont {
                sizes.append(font.pointSize)
            }
            location = NSMaxRange(range)
        }
        let counts = Dictionary(grouping: sizes, by: { $0 }).mapValues(\.count)
        return counts.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? 0
    }

    private static func matchesHeadingShape(_ line: String) -> Bool {
        if isAllCaps(line) { return true }
        let pattern = #"^(Розділ|Глава|Частина|Chapter|PART)\s+(\d+|[IVXLCDMІі]+)\b"#
        return line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func isAllCaps(_ line: String) -> Bool {
        line == line.uppercased() && line.rangeOfCharacter(from: .letters) != nil
    }
}
