import CoreGraphics
import Testing
@testable import BookReader

@Suite("Sentence flow layout")
struct SentenceFlowLayoutTests {
    @Test func framesWrapInReadingOrder() {
        let frames = SentenceFlowLayout.frames(
            for: [
                CGSize(width: 40, height: 20),
                CGSize(width: 30, height: 20),
                CGSize(width: 40, height: 20),
            ],
            in: 100
        )

        #expect(frames == [
            CGRect(x: 0, y: 0, width: 40, height: 20),
            CGRect(x: 40, y: 0, width: 30, height: 20),
            CGRect(x: 0, y: 20, width: 40, height: 20),
        ])
    }

    @Test func pointMapsToTheSentenceUnderIt() {
        let frames = SentenceFlowLayout.frames(
            for: [
                CGSize(width: 40, height: 20),
                CGSize(width: 30, height: 20),
                CGSize(width: 40, height: 20),
            ],
            in: 100
        )

        #expect(SentenceFlowLayout.index(at: CGPoint(x: 10, y: 10), in: frames) == 0)
        #expect(SentenceFlowLayout.index(at: CGPoint(x: 65, y: 10), in: frames) == 1)
        #expect(SentenceFlowLayout.index(at: CGPoint(x: 10, y: 25), in: frames) == 2)
        // The vertical gap between rows and the trailing space are not a sentence.
        #expect(SentenceFlowLayout.index(at: CGPoint(x: 75, y: 10), in: frames) == nil)
        #expect(SentenceFlowLayout.index(at: CGPoint(x: 50, y: 25), in: frames) == nil)
    }

    @Test func horizontalSpacingSeparatesSentencesAndWrapsBeforeOverflow() {
        let spaced = SentenceFlowLayout.frames(
            for: [
                CGSize(width: 20, height: 20),
                CGSize(width: 20, height: 20),
            ],
            in: 100,
            horizontalSpacing: 4
        )
        #expect(spaced[1].minX == 24)

        let wide = SentenceFlowLayout.frames(
            for: [
                CGSize(width: 120, height: 20),
                CGSize(width: 20, height: 20),
            ],
            in: 100
        )
        #expect(wide[1].origin == CGPoint(x: 0, y: 20))
    }

    @Test func emptyParagraphHasNoFrames() {
        #expect(SentenceFlowLayout.frames(for: [], in: 320).isEmpty)
        #expect(SentenceFlowLayout.index(at: .zero, in: []) == nil)
    }
}
