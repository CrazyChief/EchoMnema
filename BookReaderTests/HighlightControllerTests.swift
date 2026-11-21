import XCTest
@testable import BookReader

@MainActor
final class HighlightControllerTests: XCTestCase {
    private let sentence = SentenceID(bookID: UUID(), chapter: 0, index: 4)

    func testDragDropsFollowAndOffersThePillOnlyWhileSpeaking() {
        let controller = HighlightController()
        controller.sentenceChanged(sentence)
        controller.playbackChanged(true)
        XCTAssertTrue(controller.followMode)
        XCTAssertFalse(controller.showsFollowPill)

        controller.userDidDrag()
        XCTAssertFalse(controller.followMode)
        XCTAssertTrue(controller.showsFollowPill)

        controller.playbackChanged(false)
        XCTAssertFalse(controller.showsFollowPill)

        controller.playbackChanged(true)
        controller.sentenceChanged(nil)
        XCTAssertFalse(controller.showsFollowPill)
    }

    func testResumeFollowingClearsThePill() {
        let controller = HighlightController()
        controller.sentenceChanged(sentence)
        controller.playbackChanged(true)
        controller.userDidDrag()
        controller.resumeFollowing()

        XCTAssertTrue(controller.followMode)
        XCTAssertFalse(controller.showsFollowPill)

        controller.sentenceChanged(SentenceID(bookID: sentence.bookID, chapter: 1, index: 0))
        XCTAssertEqual(controller.activeSentence?.chapter, 1)
    }
}
