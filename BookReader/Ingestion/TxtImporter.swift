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
            } else {
                currentParagraphs.append(
                    Paragraph(sentences: sentences(in: paragraph, bookID: bookID, chapter: chapters.count))
                )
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
                    result.append(current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
                    current.removeAll()
                }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty {
            result.append(current.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return result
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

    /// ICU sentence breaking covers initials, decimals and quotes. T015 swaps in the
    /// curated en/uk segmenter when the import pipeline is wired.
    /// Shared with `EpubImporter` until T015 replaces ICU breaking with the curated segmenter.
    static func sentences(
        in paragraph: String,
        bookID: UUID,
        chapter: Int,
        startingAt startIndex: Int = 0
    ) -> [Sentence] {
        var texts: [String] = []
        paragraph.enumerateSubstrings(in: paragraph.startIndex..., options: .bySentences) { substring, _, _, _ in
            guard let text = substring?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return }
            texts.append(text)
        }
        return texts.enumerated().map { index, text in
            Sentence(id: SentenceID(bookID: bookID, chapter: chapter, index: startIndex + index), text: text)
        }
    }
}
