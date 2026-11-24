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

/// What the running-head pass removed from a PDF, ready for the import report.
struct PdfImportReport: Sendable, Equatable {
    var removedLineCount = 0
    /// Up to three distinct removed lines, so a wrong rule is visible in one import.
    var examples: [String] = []

    var summary: String? {
        guard removedLineCount > 0 else { return nil }
        let sample = examples.joined(separator: " · ")
        let noun = removedLineCount == 1 ? "line" : "lines"
        return sample.isEmpty
            ? "\(removedLineCount) running head or page number \(noun) removed"
            : "\(removedLineCount) running head or page number \(noun) removed (e.g. \(sample))"
    }
}

/// PDF text: one paragraph per page. Scanned pages are refused instead of importing an empty book.
enum PdfImporter {
    static func parse(data: Data, bookID: UUID, fallbackTitle: String) throws -> BookDocument {
        try parseWithReport(data: data, bookID: bookID, fallbackTitle: fallbackTitle).document
    }

    static func parseWithReport(
        data: Data,
        bookID: UUID,
        fallbackTitle: String
    ) throws -> (document: BookDocument, report: PdfImportReport) {
        guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 else {
            throw ImportError.unreadable
        }
        let pageTexts = (0..<pdf.pageCount).map { pdf.page(at: $0)?.string ?? "" }

        let sparsePages = pageTexts.filter { nonWhitespaceCount($0) < 20 }.count
        guard Double(sparsePages) / Double(pageTexts.count) <= 0.8 else {
            throw ImportError.needsOCR
        }

        let (pageBodies, report) = strippedPageBodies(
            pdf: pdf,
            pageTexts: pageTexts,
            fallbackTitle: fallbackTitle
        )

        var bodies: [(text: String, page: Int)] = []
        for (page, text) in pageBodies.enumerated() where !text.isEmpty {
            // A wrapped word can straddle a page break: merge the two pages'
            // text into one paragraph instead of leaving a hyphen and a gap.
            // The merged paragraph keeps the page it starts on.
            if let previous = bodies.last,
               let last = previous.text.last,
               TxtImporter.isLineBreakHyphen(last),
               let first = text.first,
               first.isLowercase {
                bodies[bodies.count - 1].text.removeLast()
                bodies[bodies.count - 1].text += text
            } else {
                bodies.append((text, page))
            }
        }

        var paragraphs: [Paragraph] = []
        var sentenceIndex = 0
        for body in bodies {
            let sentences = TxtImporter.sentences(
                in: body.text,
                bookID: bookID,
                chapter: 0,
                startingAt: sentenceIndex
            )
            guard !sentences.isEmpty else { continue }
            sentenceIndex += sentences.count
            paragraphs.append(Paragraph(sentences: sentences, page: body.page))
        }

        return (
            BookDocument(
                chapters: [BookDocument.Chapter(index: 0, title: fallbackTitle, paragraphs: paragraphs)]
            ),
            report
        )
    }

    private enum Band {
        case top
        case bottom
    }

    /// One page's lines and the line indices that sit in its running-head bands.
    private struct PageZone {
        let lines: [String]
        let top: Set<Int>
        let bottom: Set<Int>
        /// The number printed on this page when it can be read, else the 1-based sheet number.
        let ownNumber: Int
    }

    private static func strippedPageBodies(
        pdf: PDFDocument,
        pageTexts: [String],
        fallbackTitle: String
    ) -> ([String], PdfImportReport) {
        let pages = pageTexts.map { $0.components(separatedBy: .newlines) }
        // A one- or two-page document has no room to prove a repeated line is a head.
        guard pages.count >= 3 else {
            return (pages.map { TxtImporter.joiningLines($0, separator: " ") }, PdfImportReport())
        }

        let zones = makeZones(pdf: pdf, pageTexts: pageTexts, pages: pages)
        var titles = Set([normalised(fallbackTitle).lowercased()])
        if let title = pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String {
            titles.insert(normalised(title).lowercased())
        }

        var topPages: [String: Int] = [:]
        var bottomPages: [String: Int] = [:]
        for zone in zones {
            for index in zone.top {
                topPages[normalised(zone.lines[index]), default: 0] += 1
            }
            for index in zone.bottom {
                bottomPages[normalised(zone.lines[index]), default: 0] += 1
            }
        }

        var removed: [Int: Set<Int>] = [:]
        var trimmed: [Int: [Int: String]] = [:]
        var report = PdfImportReport()
        for (page, zone) in zones.enumerated() {
            let bands: [(Band, Set<Int>)] = [(.top, zone.top), (.bottom, zone.bottom)]
            for (band, indices) in bands {
                let pageCounts = band == .top ? topPages : bottomPages
                for index in indices.sorted() {
                    let raw = normalised(zone.lines[index])
                    guard !raw.isEmpty, !(removed[page]?.contains(index) ?? false) else { continue }

                    // Some layouts glue the footer number to the last footnote line
                    // ("... 2003. – 195 P.107"). Strip only that trailing number and
                    // keep the line's real text.
                    var line = raw
                    var strippedPageNumber = false
                    var strippedExample: String?
                    if band == .bottom,
                       let range = trailingPageNumberRange(in: raw, ownNumber: zone.ownNumber, pageIndex: page) {
                        line = normalised((raw as NSString).substring(to: range.location))
                        strippedPageNumber = true
                        strippedExample = (raw as NSString).substring(with: range)
                    }

                    let isPageNumber = isPageNumberLine(line, pageCount: pages.count)
                    let repeatsInBand = (pageCounts[line] ?? 0) >= 3
                    let isChapterTitle = titles.contains(line.lowercased())
                    let dropWholeLine = line.isEmpty || isPageNumber || repeatsInBand || isChapterTitle

                    if dropWholeLine {
                        removed[page, default: []].insert(index)
                    } else if strippedPageNumber {
                        trimmed[page, default: [:]][index] = line
                    } else {
                        continue
                    }

                    report.removedLineCount += 1
                    let example = strippedExample ?? line
                    if report.examples.count < 3, !report.examples.contains(example) {
                        report.examples.append(example)
                    }
                }
            }
        }

        let bodies = zones.enumerated().map { page, zone in
            let dropped = removed[page] ?? []
            let replacements = trimmed[page] ?? [:]
            let kept = zone.lines.enumerated()
                .filter { !dropped.contains($0.offset) }
                .map { replacements[$0.offset] ?? $0.element }
            return TxtImporter.joiningLines(kept, separator: " ")
        }
        return (bodies, report)
    }

    private static func makeZones(
        pdf: PDFDocument,
        pageTexts: [String],
        pages: [[String]]
    ) -> [PageZone] {
        pageTexts.indices.map { index in
            let lines = pages[index]
            let nonBlank = lines.indices.filter { !normalised(lines[$0]).isEmpty }
            guard let page = pdf.page(at: index), !nonBlank.isEmpty else {
                return PageZone(lines: lines, top: [], bottom: [], ownNumber: index + 1)
            }

            let height = page.bounds(for: .mediaBox).height
            let ranges = lineRanges(in: pageTexts[index], lines: lines)
            func fractions(at line: Int) -> (top: Double, bottom: Double)? {
                guard ranges.indices.contains(line),
                      let selection = page.selection(for: ranges[line]) else { return nil }
                let bounds = selection.bounds(for: page)
                guard !bounds.isNull, height > 0 else { return nil }
                return (bounds.maxY / height, bounds.minY / height)
            }

            var top = Set<Int>()
            var bottom = Set<Int>()
            let edge = Set(Array(nonBlank.prefix(4)) + Array(nonBlank.suffix(4)))
            for line in nonBlank {
                let text = normalised(lines[line])
                // PDFKit's text order is not always visual order (a footer can be
                // the first line). Look at every page-number-shaped line and at the
                // first/last few lines, then let the text bounds place the band.
                guard edge.contains(line) || isPageNumberLine(text, pageCount: pdf.pageCount) else {
                    continue
                }
                if let f = fractions(at: line) {
                    if f.top >= 0.88 {
                        top.insert(line)
                    } else if f.bottom <= 0.12 {
                        bottom.insert(line)
                    }
                } else if nonBlank.prefix(2).contains(line) {
                    top.insert(line)
                } else if nonBlank.suffix(2).contains(line) {
                    bottom.insert(line)
                }
            }

            // A bare number in either band is the page's own printed number; footer wins.
            let bandLines = Array(bottom).sorted().map { normalised(lines[$0]) }
                + Array(top).sorted().map { normalised(lines[$0]) }
            let ownNumber = bandLines.lazy
                .compactMap { Int($0) }
                .first { $0 >= 1 && $0 <= pdf.pageCount } ?? (index + 1)
            return PageZone(lines: lines, top: top, bottom: bottom, ownNumber: ownNumber)
        }
    }

    private static func lineRanges(in text: String, lines: [String]) -> [NSRange] {
        var ranges: [NSRange] = []
        var location = 0
        for line in lines {
            let length = (line as NSString).length
            ranges.append(NSRange(location: location, length: length))
            location += length + 1
        }
        return ranges
    }

    /// The page number when it is glued to the end of the footer band's line.
    private static func trailingPageNumberRange(
        in line: String,
        ownNumber: Int,
        pageIndex: Int
    ) -> NSRange? {
        let ns = line as NSString
        guard ns.length > 1,
              let regex = try? NSRegularExpression(pattern: #"(\d{1,4})$"#),
              let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length))
        else { return nil }

        let digits = ns.substring(with: match.range(at: 1))
        guard let value = Int(digits), value == ownNumber || value == pageIndex + 1 else { return nil }
        let prefixEnd = match.range.location
        guard prefixEnd > 0 else { return nil }

        // A space before the digits marks a real footnote reference ("С. 36").
        let previous = ns.character(at: prefixEnd - 1)
        guard let scalar = UnicodeScalar(previous),
              !CharacterSet.whitespacesAndNewlines.contains(scalar)
        else { return nil }
        return NSRange(location: prefixEnd, length: match.range.length)
    }

    /// Digits, roman numerals, either mixed, or the shapes `Стор. 12` / `- 12 -` / `12 | Розділ`.
    private static func isPageNumberLine(_ line: String, pageCount: Int) -> Bool {
        if hasNumberTokens(pageCount: pageCount, line: line) { return true }

        let patterns = [
            #"^(?:стор\.?|page|с\.)\s*(\d{1,4})$"#,
            #"^[-–—]\s*(\d{1,4})\s*[-–—]$"#,
            #"^(\d{1,4})\s*[|•·]\s*\S.*$"#,
        ]
        let ns = line as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length))
            else { continue }
            let number = ns.substring(with: match.range(at: 1))
            if let value = Int(number), value >= 1, value <= pageCount { return true }
        }
        return false
    }

    private static func hasNumberTokens(pageCount: Int, line: String) -> Bool {
        let tokens = line.lowercased().split { !$0.isLetter && !$0.isNumber }
        guard !tokens.isEmpty, tokens.count <= 2 else { return false }

        var sawNumber = false
        for token in tokens {
            if token.allSatisfy(\.isNumber) {
                guard let value = Int(token), value >= 1, value <= pageCount else { return false }
                sawNumber = true
            } else if let value = romanValue(String(token)), value >= 1, value <= pageCount {
                sawNumber = true
            } else {
                return false
            }
        }
        return sawNumber
    }

    private static func romanValue(_ token: String) -> Int? {
        let upper = token.uppercased()
        guard !upper.isEmpty, upper.count <= 8,
              upper.range(
                  of: #"^M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$"#,
                  options: .regularExpression
              ) != nil
        else { return nil }

        let values: [Character: Int] = [
            "I": 1, "V": 5, "X": 10, "L": 50, "C": 100, "D": 500, "M": 1000,
        ]
        var total = 0
        var previous = 0
        for character in upper.reversed() {
            guard let value = values[character] else { return nil }
            if value < previous {
                total -= value
            } else {
                total += value
                previous = value
            }
        }
        return total
    }

    private static func nonWhitespaceCount(_ text: String) -> Int {
        text.reduce(0) { count, character in character.isWhitespace ? count : count + 1 }
    }

    private static func normalised(_ line: String) -> String {
        line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
