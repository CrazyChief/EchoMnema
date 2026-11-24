import AVFoundation
import Foundation
import MediaPlayer
import SwiftData
import Testing
@testable import BookReader

@MainActor
@Suite("Now Playing controller")
struct NowPlayingControllerTests {
    private struct Harness {
        let root: URL
        let container: ModelContainer
        let context: ModelContext
        let book: Book
        let document: BookDocument
        let coordinator: PlaybackCoordinator
        let graph: AudioGraph
        let controller: NowPlayingController
    }

    private func makeHarness(
        chapterSentenceCounts: [Int],
        characters: Int = 40
    ) async throws -> Harness {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NowPlayingControllerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let container = try ModelContainer.app(url: root.appendingPathComponent("library.store"))
        let context = ModelContext(container)
        let bookID = UUID()

        let book = Book(
            id: bookID,
            title: "The Long Sentence",
            author: "Ada Lovelace",
            format: "txt",
            sourcePath: root.appendingPathComponent("source.txt").path,
            sourceLanguage: "en"
        )
        book.chapters = chapterSentenceCounts.enumerated().map { chapter, count in
            Chapter(
                index: chapter,
                title: "Chapter \(chapter + 1)",
                sentenceIDs: (0..<count).map { "\(chapter):\($0)" },
                wordCount: count * 10
            )
        }
        context.insert(book)
        try context.save()

        let document = BookDocument(chapters: chapterSentenceCounts.enumerated().map { chapter, count in
            BookDocument.Chapter(
                index: chapter,
                title: "Chapter \(chapter + 1)",
                paragraphs: [
                    Paragraph(sentences: (0..<count).map { index in
                        Sentence(
                            id: SentenceID(bookID: bookID, chapter: chapter, index: index),
                            text: String(repeating: "a", count: characters)
                        )
                    })
                ]
            )
        })

        let engine = FakeTTSEngine()
        try await engine.load { _ in }
        let graph = AudioGraph(output: .offline)
        let coordinator = PlaybackCoordinator(
            document: document,
            queue: SynthesisQueue(
                engine: engine,
                cache: AudioCache(root: root.appendingPathComponent("audio", isDirectory: true))
            ),
            graph: graph,
            voice: FakeTTSEngine.defaultVoiceID
        )
        let controller = NowPlayingController(configuresSystemIntegration: false)
        controller.adopt(
            coordinator: coordinator,
            book: book,
            document: document,
            context: context,
            voiceName: "Fake English"
        )
        return Harness(
            root: root,
            container: container,
            context: context,
            book: book,
            document: document,
            coordinator: coordinator,
            graph: graph,
            controller: controller
        )
    }

    private func waitUntil(
        timeout: TimeInterval = 3,
        _ condition: @escaping @MainActor () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    @Test func remoteCommandsDriveTheSingleTransport() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3])
        let controller = harness.controller

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }
        #expect(controller.snapshot.state == .playing)

        controller.remotePause()
        #expect(controller.snapshot.state == .paused)

        controller.remotePlay()
        controller.remoteNext()
        #expect(harness.coordinator.cursor?.index == 1)

        controller.remotePrevious()
        #expect(harness.coordinator.cursor?.index == 0)
        await waitUntil { controller.snapshot.state == .playing }

        controller.remoteToggle()
        #expect(controller.snapshot.state == .paused)
        controller.remoteToggle()
        #expect(controller.snapshot.state == .playing)
    }

    @Test func dismissingMiniPlayerKeepsNarrationRunning() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3])
        let controller = harness.controller

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }

        controller.dismissMiniPlayer()
        #expect(controller.isMiniPlayerDismissed)
        #expect(controller.snapshot.state == .playing)
        #expect(controller.snapshot.hasSession)

        // The same session keeps answering transport while the bar is hidden.
        controller.remoteNext()
        #expect(harness.coordinator.cursor?.index == 1)
        await waitUntil { controller.snapshot.state == .playing }
        controller.remotePause()
        #expect(controller.snapshot.state == .paused)

        controller.showMiniPlayer()
        #expect(!controller.isMiniPlayerDismissed)

        // A new session is not born dismissed.
        controller.dismissMiniPlayer()
        controller.start(book: harness.book, context: harness.context, force: true)
        #expect(!controller.isMiniPlayerDismissed)
    }

    @Test func restoringTheActiveSessionRehydratesTheBarAfterRelaunch() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3, 2])
        let textURL = harness.root.appendingPathComponent("text.json")
        try JSONEncoder().encode(harness.document).write(to: textURL)
        harness.book.textPath = textURL.path
        try harness.context.save()

        setenv("BOOKREADER_FAKE_TTS", "1", 1)
        defer { unsetenv("BOOKREADER_FAKE_TTS") }

        let first = NowPlayingController(configuresSystemIntegration: false)
        first.start(book: harness.book, context: harness.context, autoplay: false)
        await waitUntil { first.snapshot.hasSession && !first.snapshot.isPreparing }
        #expect(first.snapshot.bookID == harness.book.id)
        #expect(!first.snapshot.isPlaying)

        // A fresh controller is the cold-launch path: no demo environment.
        let relaunched = NowPlayingController(configuresSystemIntegration: false)
        relaunched.restoreLastSession(context: harness.context)
        await waitUntil { relaunched.snapshot.hasSession && !relaunched.snapshot.isPreparing }
        #expect(relaunched.snapshot.bookID == harness.book.id)
        #expect(relaunched.snapshot.title == harness.book.title)
        #expect(!relaunched.snapshot.isPlaying)

        // Stop is not a relaunch: it discards the remembered session.
        relaunched.stop()
        let afterStop = NowPlayingController(configuresSystemIntegration: false)
        afterStop.restoreLastSession(context: harness.context)
        #expect(!afterStop.snapshot.hasSession)
    }

    @Test func interruptionResumesOnlyWithShouldResume() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3])
        let controller = harness.controller

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }

        controller.handleInterruption(.began, options: [])
        #expect(controller.snapshot.state == .paused)

        controller.handleInterruption(.ended, options: [])
        #expect(controller.snapshot.state == .paused)

        controller.handleInterruption(.ended, options: [.shouldResume])
        #expect(controller.snapshot.state == .paused)

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }
        controller.handleInterruption(.began, options: [])
        controller.handleInterruption(.ended, options: [.shouldResume])
        await waitUntil { controller.snapshot.state == .playing }
        #expect(controller.snapshot.state == .playing)
    }

    @Test func unpluggingHeadphonesPauses() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3])
        let controller = harness.controller

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }

        controller.handleRouteChange(.oldDeviceUnavailable)
        #expect(controller.snapshot.state == .paused)
    }

    @Test func pauseBeforeFirstBufferStopsAutoplay() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3])
        let controller = harness.controller

        controller.remotePlay()
        controller.remotePause()
        try await Task.sleep(nanoseconds: 500_000_000)

        #expect(controller.snapshot.state != .playing)
    }

    @Test func chapterProgressCountsSentencesNotElapsedAudio() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [5, 4])
        let controller = harness.controller

        #expect(controller.snapshot.chapterNumber == 1)
        #expect(controller.snapshot.sentenceCount == 5)
        #expect(controller.snapshot.progress == 0)

        controller.nextSentence()
        #expect(controller.snapshot.sentenceIndex == 1)
        #expect(controller.snapshot.progress == 0.2)

        controller.seek(toChapter: 1)
        #expect(controller.snapshot.chapterNumber == 2)
        #expect(controller.snapshot.chapterTitle == "Chapter 2")
        #expect(controller.snapshot.sentenceCount == 4)
        #expect(controller.snapshot.progress == 0)
        #expect(controller.snapshot.chapters.map(\.id) == [0, 1])
    }

    @Test func lockScreenMetadataCarriesChapterPositionAndRate() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [3, 2])
        let controller = harness.controller

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }

        let info = controller.makeNowPlayingInfo()
        #expect(info[MPMediaItemPropertyTitle] as? String == "The Long Sentence")
        #expect(info[MPMediaItemPropertyArtist] as? String == "Ada Lovelace")
        #expect(info[MPNowPlayingInfoPropertyChapterNumber] as? Int == 1)
        #expect(info[MPNowPlayingInfoPropertyChapterCount] as? Int == 2)
        #expect((info[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.floatValue == 1)
        #expect((info[MPNowPlayingInfoPropertyPlaybackProgress] as? NSNumber)?.doubleValue == 0)
        #expect((info[MPMediaItemPropertyPlaybackDuration] as? NSNumber)?.doubleValue == 12)
        #expect((info[MPNowPlayingInfoPropertyElapsedPlaybackTime] as? NSNumber)?.doubleValue == 0)

        controller.remotePause()
        let paused = controller.makeNowPlayingInfo()
        #expect((paused[MPNowPlayingInfoPropertyPlaybackRate] as? NSNumber)?.floatValue == 0)
    }

    @Test func lastSentenceMarksTheBookFinished() async throws {
        let harness = try await makeHarness(chapterSentenceCounts: [1], characters: 2)
        let controller = harness.controller

        controller.remotePlay()
        await waitUntil { controller.snapshot.state == .playing }

        try harness.graph.renderOffline(frames: 8_000) { _ in }
        await waitUntil { controller.snapshot.isFinished }

        #expect(controller.snapshot.isFinished)
        #expect(controller.snapshot.isPlaying == false)
        #expect(controller.snapshot.progress == 1)
        #expect(harness.book.progress?.finished == true)
        #expect(harness.book.progress?.chapterIndex == 0)
        #expect(harness.book.progress?.sentenceIndex == 0)
    }
}
