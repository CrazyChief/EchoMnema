import CoreText
import Foundation
import UIKit

/// How the reader lays out a chapter. Continuous is the default; paginated is
/// an explicit per-book choice.
enum ReadingMode: String, CaseIterable, Identifiable, Sendable {
    case continuous
    case paginated

    var id: String { rawValue }

    var title: String {
        switch self {
        case .continuous: "Continuous"
        case .paginated: "Paginated"
        }
    }

    static func stored(_ raw: String?) -> ReadingMode {
        raw.flatMap(ReadingMode.init(rawValue:)) ?? .continuous
    }
}

/// The two page numbers are different facts: the screen counter says where the
/// reader is at this type size; the printed label is the source book's page.
enum PageLabels {
    static func screen(page: Int, of count: Int, ukrainian: Bool) -> String {
        ukrainian ? "Сторінка \(page) з \(count)" : "Page \(page) of \(count)"
    }

    static func printed(page: Int, ukrainian: Bool) -> String {
        ukrainian ? "стор. \(page) друк." : "print p. \(page)"
    }

    static func printedAccessibility(page: Int, ukrainian: Bool) -> String {
        ukrainian ? "Друкована сторінка \(page)" : "Printed page \(page)"
    }
}

/// Projects one chapter onto screens of text with CoreText. Pagination is not a
/// document fact: the same chapter and type settings always break the same way,
/// and the sentence→page map is the only answer to "which page is sentence X on".
struct PageLayoutEngine {
    struct Typography: Hashable, Sendable {
        var size: CGFloat
        var lineHeight: CGFloat
        var font: FLXReadingFont
    }

    /// The smallest unit of displayed text: one sentence, or its translation.
    struct Segment: Hashable, Sendable {
        let text: String
        let sentence: SentenceID
        var muted = false
        var translated = false
    }

    /// A paragraph. Segments stay inline; blocks are separated by paragraph spacing.
    struct Block: Hashable, Sendable {
        var segments: [Segment]
    }

    /// A piece of one block on one page, split at a line boundary.
    struct Run: Equatable, Sendable {
        let text: String
        let sentence: SentenceID
        let muted: Bool
        let translated: Bool
    }

    struct Fragment: Equatable, Sendable {
        let runs: [Run]

        var text: String { runs.map(\.text).joined() }
    }

    struct Page: Equatable, Sendable {
        let fragments: [Fragment]
        /// Every character in the page range, including paragraph separators.
        let text: String

        var firstSentence: SentenceID? { fragments.first?.runs.first?.sentence }
    }

    struct Layout: Equatable, Sendable {
        let sourceText: String
        let pages: [Page]
        let sentencePages: [SentenceID: Int]

        var pageCount: Int { pages.count }

        func page(for sentence: SentenceID) -> Int? { sentencePages[sentence] }
    }

    // MARK: Pagination

    /// Pure layout. `layout(bookID:…)` adds the cache for the reader.
    static func paginate(
        blocks: [Block],
        size: CGSize,
        typography: Typography
    ) -> Layout {
        let built = build(blocks: blocks, typography: typography)
        let empty = Layout(sourceText: built.content.string, pages: [], sentencePages: [:])
        guard size.width > 1, size.height > 1, built.content.length > 0 else { return empty }

        let ranges = pageRanges(of: built.content, size: size)
        guard !ranges.isEmpty else { return empty }
        let source = built.content.string as NSString

        var pages: [Page] = []
        pages.reserveCapacity(ranges.count)
        for range in ranges {
            pages.append(
                Page(
                    fragments: fragments(in: range, blocks: built.blocks, source: source),
                    text: source.substring(with: range)
                )
            )
        }

        var sentencePages: [SentenceID: Int] = [:]
        for (sentence, sentenceRange) in built.sentences {
            if let index = ranges.firstIndex(where: {
                sentenceRange.location >= $0.location
                    && sentenceRange.location < $0.location + $0.length
            }) {
                sentencePages[sentence] = index
            }
        }

        return Layout(sourceText: built.content.string, pages: pages, sentencePages: sentencePages)
    }

    /// Cached projection for the reading view. The key covers every input that
    /// can change a break, so a type or size change cannot reuse stale pages.
    static func layout(
        bookID: UUID,
        chapterIndex: Int,
        blocks: [Block],
        size: CGSize,
        typography: Typography
    ) -> Layout {
        let key = Key(
            bookID: bookID,
            chapterIndex: chapterIndex,
            textHash: stableHash(blocks),
            textLength: blocks.reduce(0) { $0 + $1.segments.reduce(0) { $0 + $1.text.utf16.count } },
            width: Int((size.width * 100).rounded()),
            height: Int((size.height * 100).rounded()),
            size: typography.size,
            lineHeight: typography.lineHeight,
            font: typography.font
        )
        return Cache.shared.layout(for: key) {
            paginate(blocks: blocks, size: size, typography: typography)
        }
    }

    // MARK: CoreText

    struct Built {
        let content: NSAttributedString
        let sentences: [SentenceID: NSRange]
        let blocks: [BlockRanges]
    }

    struct BlockRanges {
        let range: NSRange
        let segments: [(Segment, NSRange)]
    }

    private static func build(blocks: [Block], typography: Typography) -> Built {
        let result = NSMutableAttributedString()
        var sentences: [SentenceID: NSRange] = [:]
        var blockRanges: [BlockRanges] = []
        blockRanges.reserveCapacity(blocks.count)

        for (index, block) in blocks.enumerated() {
            let blockStart = result.length
            var segmentRanges: [(Segment, NSRange)] = []
            for (segmentIndex, segment) in block.segments.enumerated() {
                let start = result.length
                result.append(NSAttributedString(string: segment.text))
                if segmentIndex < block.segments.count - 1 {
                    result.append(NSAttributedString(string: " "))
                }
                let range = NSRange(location: start, length: result.length - start)
                segmentRanges.append((segment, range))
                // The source rendering owns the cursor page; a translation of the
                // same sentence must never move the map to a later page.
                if sentences[segment.sentence] == nil {
                    sentences[segment.sentence] = range
                }
            }
            blockRanges.append(
                BlockRanges(
                    range: NSRange(location: blockStart, length: result.length - blockStart),
                    segments: segmentRanges
                )
            )
            if index < blocks.count - 1 {
                result.append(NSAttributedString(string: "\n"))
            }
        }

        let style = NSMutableParagraphStyle()
        style.lineSpacing = FLXReading.lineSpacing(
            for: typography.size,
            lineHeight: typography.lineHeight
        )
        style.paragraphSpacing = FLXReading.paragraphSpacing
        style.lineBreakMode = .byWordWrapping
        result.addAttributes(
            [
                .font: uiFont(for: typography.font, size: typography.size),
                .paragraphStyle: style,
            ],
            range: NSRange(location: 0, length: result.length)
        )
        return Built(content: result, sentences: sentences, blocks: blockRanges)
    }

    /// The only font construction CoreText sees; mirrored by `FLXReading`.
    private static func uiFont(for family: FLXReadingFont, size: CGFloat) -> UIFont {
        let base = UIFont.systemFont(ofSize: size)
        guard family == .serif,
              let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func pageRanges(of content: NSAttributedString, size: CGSize) -> [NSRange] {
        let framesetter = CTFramesetterCreateWithAttributedString(content)
        let path = CGPath(rect: CGRect(origin: .zero, size: size), transform: nil)
        let source = content.string as NSString

        var ranges: [NSRange] = []
        var location = 0
        while location < content.length {
            let frame = CTFramesetterCreateFrame(
                framesetter,
                CFRange(location: location, length: 0),
                path,
                nil
            )
            var length = CTFrameGetVisibleStringRange(frame).length
            // Never clip a token CoreText cannot break: advance by one composed
            // character so the next page starts after the unbreakable glyph.
            if length <= 0 {
                length = source.rangeOfComposedCharacterSequence(at: location).length
            }
            let end = min(location + max(length, 1), content.length)
            ranges.append(NSRange(location: location, length: end - location))
            location = end
        }
        return ranges
    }

    // MARK: Fragments

    private static func fragments(
        in page: NSRange,
        blocks: [BlockRanges],
        source: NSString
    ) -> [Fragment] {
        let pageEnd = page.location + page.length
        var result: [Fragment] = []
        for block in blocks {
            let lower = max(page.location, block.range.location)
            let upper = min(pageEnd, block.range.location + block.range.length)
            guard lower < upper else { continue }
            var runs: [Run] = []
            for (segment, range) in block.segments {
                let start = max(lower, range.location)
                let end = min(upper, range.location + range.length)
                guard start < end else { continue }
                runs.append(
                    Run(
                        text: source.substring(with: NSRange(location: start, length: end - start)),
                        sentence: segment.sentence,
                        muted: segment.muted,
                        translated: segment.translated
                    )
                )
            }
            if !runs.isEmpty {
                result.append(Fragment(runs: runs))
            }
        }
        return result
    }

    // MARK: Stable hash

    private static func stableHash(_ blocks: [Block]) -> UInt64 {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for block in blocks {
            for segment in block.segments {
                for byte in segment.text.utf8 {
                    hash ^= UInt64(byte)
                    hash &*= 1_099_511_628_211
                }
                hash ^= segment.muted ? 0x1f : 0x1e
                hash &*= 1_099_511_628_211
                hash ^= segment.translated ? 0x1d : 0x1c
                hash &*= 1_099_511_628_211
            }
            hash ^= 0x1b
            hash &*= 1_099_511_628_211
        }
        return hash
    }

    private struct Key: Hashable {
        let bookID: UUID
        let chapterIndex: Int
        let textHash: UInt64
        let textLength: Int
        let width: Int
        let height: Int
        let size: CGFloat
        let lineHeight: CGFloat
        let font: FLXReadingFont
    }

    private final class Cache: @unchecked Sendable {
        static let shared = Cache()

        private let lock = NSLock()
        private var store: [Key: Layout] = [:]
        private var order: [Key] = []

        func layout(for key: Key, make: () -> Layout) -> Layout {
            lock.lock()
            defer { lock.unlock() }
            if let existing = store[key] { return existing }
            let value = make()
            store[key] = value
            order.append(key)
            if order.count > 12 {
                store.removeValue(forKey: order.removeFirst())
            }
            return value
        }
    }
}
