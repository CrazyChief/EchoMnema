import Foundation

/// Plain text: paragraphs are blank-line separated, chapters are heuristic.
enum TxtImporter {
    /// `title` is the filename without its extension, used when no chapter heading exists.
    static func parse(
        data: Data,
        bookID: UUID,
        title: String,
        encoding: String.Encoding? = nil
    ) -> BookDocument {
        let (text, _) = EncodingDetector.decode(data, override: encoding)
        let paragraphs = self.paragraphs(in: normaliseNewlines(text))

        var chapters: [BookDocument.Chapter] = []
        var currentTitle: String? = title
        var currentParagraphs: [Paragraph] = []
        var sentenceIndex = 0

        for paragraph in paragraphs {
            if isChapterHeading(paragraph) {
                // A leading heading replaces the filename title instead of leaving an empty chapter.
                if !currentParagraphs.isEmpty {
                    chapters.append(
                        BookDocument.Chapter(
                            index: chapters.count,
                            title: currentTitle,
                            paragraphs: currentParagraphs
                        )
                    )
                }
                currentTitle = paragraph
                currentParagraphs = []
                sentenceIndex = 0
            } else {
                let paragraphSentences = sentences(
                    in: paragraph,
                    bookID: bookID,
                    chapter: chapters.count,
                    startingAt: sentenceIndex
                )
                sentenceIndex += paragraphSentences.count
                currentParagraphs.append(Paragraph(sentences: paragraphSentences))
            }
        }
        if !currentParagraphs.isEmpty || chapters.isEmpty {
            chapters.append(
                BookDocument.Chapter(index: chapters.count, title: currentTitle, paragraphs: currentParagraphs)
            )
        }
        return BookDocument(chapters: chapters)
    }

    private static func normaliseNewlines(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func paragraphs(in text: String) -> [String] {
        var result: [String] = []
        var current: [Substring] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.allSatisfy(\.isWhitespace) {
                if !current.isEmpty {
                    result.append(joiningLines(current.map(String.init), separator: "\n"))
                    current.removeAll()
                }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty {
            result.append(joiningLines(current.map(String.init), separator: "\n"))
        }
        return result
    }

    /// Folds physical lines into one paragraph. A line-final hyphen followed
    /// by a lowercase letter is a wrap artefact: the hyphen disappears and the
    /// halves meet with no separator. Every other boundary keeps `separator`.
    static func joiningLines(_ lines: some Sequence<String>, separator: String) -> String {
        var result = ""
        for line in lines {
            let part = line.trimmingCharacters(in: .whitespaces)
            guard !part.isEmpty else { continue }
            if let last = result.last,
               isLineBreakHyphen(last),
               let first = part.first,
               first.isLowercase {
                result.removeLast()
                result += part
            } else {
                if !result.isEmpty { result += separator }
                result += part
            }
        }
        // PDF justification can leave a space after a hyphen even without a
        // line break ("Нью- Йорку"). Keep the hyphen, drop the gap. Most
        // paragraphs have no hyphen-space at all, so skip the regex there.
        guard ["- ", "‑ ", "\u{00AD} "].contains(where: { result.contains($0) }) else {
            return result
        }
        return result.replacingOccurrences(
            of: "(\\p{L}[-‑\u{00AD}])\\s+(?=\\p{L})",
            with: "$1",
            options: .regularExpression
        )
    }

    static func isLineBreakHyphen(_ character: Character) -> Bool {
        character == "-" || character == "\u{2011}" || character == "\u{00AD}"
    }

    /// Headings are short, unpunctuated, and start with a chapter word or a number. Every
    /// paragraph is blank-line separated, so "surrounded by blank lines" is implicit.
    private static func isChapterHeading(_ paragraph: String) -> Bool {
        guard paragraph.count < 80, !paragraph.contains(where: { ".!?…".contains($0) }) else { return false }
        let chapterWord = paragraph.range(
            of: #"^(chapter|розділ|part|глава)\b"#,
            options: [.regularExpression, .caseInsensitive]
        )
        return chapterWord != nil || paragraph.range(of: #"^\d+"#, options: .regularExpression) != nil
    }

    /// Shared by the TXT, EPUB and FB2 importers so all three segment identically.
    static func sentences(
        in paragraph: String,
        bookID: UUID,
        chapter: Int,
        startingAt startIndex: Int = 0
    ) -> [Sentence] {
        SentenceSegmenter.sentences(in: paragraph).enumerated().map { index, text in
            Sentence(id: SentenceID(bookID: bookID, chapter: chapter, index: startIndex + index), text: text)
        }
    }
}
