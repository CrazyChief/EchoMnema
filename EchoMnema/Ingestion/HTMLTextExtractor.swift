import Foundation

/// Tag scanner for EPUB content and nav documents. Not a parser: it never throws on the
/// malformed HTML that real books contain, which `XMLParser` would.
enum HTMLTextExtractor {
    private static let blockTags: Set<String> = [
        "p", "div", "br", "hr", "li", "ul", "ol", "tr", "td", "th", "table", "thead", "tbody",
        "blockquote", "section", "article", "aside", "header", "footer", "main", "nav",
        "h1", "h2", "h3", "h4", "h5", "h6", "pre", "figure", "figcaption", "dl", "dt", "dd",
    ]

    /// Body text split at block boundaries, with tags, entities and scripts removed.
    static func paragraphs(from html: String) -> [String] {
        var result: [String] = []
        var current = ""
        var skipping: String?
        var index = html.startIndex

        func appendText(_ text: String) {
            guard skipping == nil else { return }
            current += decodeEntities(text)
        }

        func flush() {
            let paragraph = current.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !paragraph.isEmpty { result.append(paragraph) }
            current = ""
        }

        func handle(_ rawTag: String) {
            let tag = rawTag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !tag.isEmpty, !tag.hasPrefix("!") else { return }
            let isClosing = tag.hasPrefix("/")
            let name = tag.drop { $0 == "/" }
                .prefix { $0.isLetter || $0.isNumber }
                .lowercased()

            if let skipped = skipping {
                if isClosing, name == skipped { skipping = nil }
                return
            }
            if !isClosing, ["script", "style", "head"].contains(name) {
                skipping = name
            } else if blockTags.contains(name) {
                flush()
            }
        }

        while index < html.endIndex {
            guard let lt = html[index...].firstIndex(of: "<") else {
                appendText(String(html[index...]))
                break
            }
            appendText(String(html[index..<lt]))
            guard let gt = html[lt...].firstIndex(of: ">") else {
                appendText(String(html[lt...]))
                break
            }
            handle(String(html[html.index(after: lt)..<gt]))
            index = html.index(after: gt)
        }
        flush()
        return result
    }

    /// First `h1`, else first `h2`, used when the nav document has no entry for a chapter.
    static func firstHeading(from html: String) -> String? {
        for level in ["1", "2"] {
            let pattern = "<h\(level)\\b[^>]*>(.*?)</h\(level)>"
            guard let regex = try? NSRegularExpression(
                pattern: pattern,
                options: [.caseInsensitive, .dotMatchesLineSeparators]
            ) else { continue }
            let range = NSRange(location: 0, length: (html as NSString).length)
            guard let match = regex.firstMatch(in: html, range: range) else { continue }
            let inner = (html as NSString).substring(with: match.range(at: 1))
            if let heading = paragraphs(from: inner).first { return heading }
        }
        return nil
    }

    /// Links inside the table-of-contents nav, keyed by href without its fragment.
    /// Falls back to every link when the document has no `nav` marked as toc.
    static func tocLinks(from html: String) -> [String: String] {
        let tocBodies: [String] = matches(pattern: "<nav\\b([^>]*)>(.*?)</nav>", in: html)
            .filter { $0[1].lowercased().contains("toc") }
            .map { $0[2] }
        let blocks = tocBodies.isEmpty ? [html] : tocBodies

        var links: [String: String] = [:]
        for block in blocks {
            for match in matches(pattern: "<a\\b([^>]*)>(.*?)</a>", in: block) {
                guard let href = attribute("href", in: match[1]) else { continue }
                let key = href.split(separator: "#").first.map(String.init) ?? ""
                let title = paragraphs(from: match[2]).joined(separator: " ")
                if !key.isEmpty, !title.isEmpty { links[key] = title }
            }
        }
        return links
    }

    // MARK: - Helpers

    private static func matches(pattern: String, in string: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return [] }
        let range = NSRange(location: 0, length: (string as NSString).length)
        return regex.matches(in: string, range: range).map { match in
            (0..<match.numberOfRanges).map { index in
                let group = match.range(at: index)
                return group.location == NSNotFound ? "" : (string as NSString).substring(with: group)
            }
        }
    }

    private static func attribute(_ name: String, in attributes: String) -> String? {
        let pattern = "\\b\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\">]+))"
        guard let match = matches(pattern: pattern, in: attributes).first else { return nil }
        return match.dropFirst().first { !$0.isEmpty }
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "mdash": "—", "ndash": "–", "hellip": "…", "lsquo": "‘", "rsquo": "’",
        "ldquo": "“", "rdquo": "”", "copy": "©", "reg": "®", "deg": "°", "times": "×",
        "middot": "·", "laquo": "«", "raquo": "»",
    ]

    private static func decodeEntities(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z][a-zA-Z0-9]*);") else {
            return text
        }
        let source = text as NSString
        var result = ""
        var last = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            result += source.substring(with: NSRange(location: last, length: match.range.location - last))
            result += decodeEntity(source.substring(with: match.range(at: 1))) ?? source.substring(with: match.range)
            last = match.range.location + match.range.length
        }
        return result + source.substring(from: last)
    }

    private static func decodeEntity(_ body: String) -> String? {
        if body.hasPrefix("#x") {
            return UInt32(body.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map(String.init)
        }
        if body.hasPrefix("#") {
            return UInt32(body.dropFirst(), radix: 10).flatMap(Unicode.Scalar.init).map(String.init)
        }
        return namedEntities[body.lowercased()]
    }
}
