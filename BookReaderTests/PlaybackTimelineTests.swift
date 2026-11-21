import Foundation
import Testing
@testable import BookReader

@Suite("Playback timeline")
struct PlaybackTimelineTests {
    private func entries(count: Int, duration: TimeInterval = 1) -> [PlaybackTimeline.Entry] {
        let bookID = UUID()
        return (0..<count).map { index in
            PlaybackTimeline.Entry(
                sentence: SentenceID(bookID: bookID, chapter: 0, index: index),
                duration: duration
            )
        }
    }

    @Test func advancingAClockEmitsEveryBoundaryOnceInOrder() {
        var timeline = PlaybackTimeline(entries: entries(count: 100))
        var events: [SentenceID] = []

        for tick in stride(from: 0.0, to: 99.99, by: 0.05) {
            events.append(contentsOf: timeline.advance(to: tick))
        }

        #expect(events.count == 100)
        #expect(events.map(\.index) == Array(0..<100))
        #expect(Set(events).count == 100)
    }

    @Test func cursorReturnsSentenceAndOffsetInsideIt() throws {
        let timeline = PlaybackTimeline(entries: entries(count: 100))

        let cursor = try #require(timeline.cursor(at: 40.25))
        #expect(cursor.sentence.index == 40)
        #expect(abs(cursor.offset - 0.25) < 0.0001)

        let exactBoundary = try #require(timeline.cursor(at: 41))
        #expect(exactBoundary.sentence.index == 41)
        #expect(exactBoundary.offset == 0)
    }

    @Test func seekingBackwardsDoesNotReplayForwardBoundaries() throws {
        var timeline = PlaybackTimeline(entries: entries(count: 100))
        _ = timeline.advance(to: 90.5)

        let target = timeline.seek(to: 40.5)
        let targetSentence = try #require(target)
        #expect(targetSentence.index == 40)
        #expect(timeline.advance(to: 40.5).isEmpty)

        #expect(timeline.advance(to: 41.5).map(\.index) == [41])
    }

    @Test func theEndOfTheWindowHasNoCursor() {
        let timeline = PlaybackTimeline(entries: entries(count: 3))

        #expect(timeline.cursor(at: 3) == nil)
        #expect(timeline.cursor(at: 99) == nil)
    }
}
