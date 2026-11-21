import AVFoundation
import Foundation
import Testing
@testable import BookReader

@MainActor
@Suite("Audio graph")
struct AudioGraphTests {
    private let rate = TTSAudioFormat.sampleRate

    private func tone(_ seconds: Double) -> [Float] {
        let count = Int((seconds * rate).rounded())
        // 220 Hz over 3 s is a whole number of cycles, so buffers join with no
        // phase jump. The DC offset keeps every sample off zero: any run of
        // exact zeros in the render is a scheduling gap.
        return (0..<count).map { sample in
            Float(0.1 + 0.05 * sin(2 * .pi * 220 * Double(sample) / rate))
        }
    }

    private func longestSilence(_ samples: ArraySlice<Float>) -> Int {
        var longest = 0
        var current = 0
        for sample in samples {
            if sample == 0 {
                current += 1
                longest = max(longest, current)
            } else {
                current = 0
            }
        }
        return longest
    }

    private func append(
        _ buffer: AVAudioPCMBuffer,
        to samples: inout [Float]
    ) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }

    /// Ten minutes of back-to-back buffers, inspected sample by sample. Any
    /// scheduling hole would be a run of exact zeros between sentences.
    @Test func tenMinutesPlayBackToBackWithoutAGap() throws {
        let graph = AudioGraph(output: .offline)
        let bookID = UUID()
        let secondsPerSentence = 3.0
        let sentenceCount = 200
        let framesPerSentence = Int((secondsPerSentence * rate).rounded())

        for index in 0..<sentenceCount {
            graph.enqueue(
                tone(secondsPerSentence),
                sentence: SentenceID(bookID: bookID, chapter: 0, index: index)
            )
        }
        graph.play()
        #expect(graph.scheduledSentenceCount == sentenceCount)

        let expectedFrames = framesPerSentence * sentenceCount
        var rendered: [Float] = []
        try graph.renderOffline(
            frames: AVAudioFrameCount(expectedFrames + Int(rate * 2))
        ) { buffer in
            append(buffer, to: &rendered)
        }

        let first = try #require(rendered.firstIndex(where: { $0 != 0 }))
        let audio = rendered[first...]
        let body = audio.prefix(expectedFrames)

        // The full ten-minute render is kept as a recording for inspection.
        let recording = try AudioEvidence.write(body, name: "t035-10min.wav")
        print("T035_WAV \(recording.path)")

        #expect(audio.count >= expectedFrames)
        #expect(body.count == expectedFrames)
        #expect(body.allSatisfy { $0 != 0 })
        #expect(longestSilence(body) == 0)
    }

    /// Pause keeps the engine and the scheduled buffer; resume is only a player
    /// restart. On a realtime output the resume must audibly advance < 200 ms.
    @Test func pauseKeepsTheEngineWarmAndResumeIsInstant() async throws {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)

        let graph = AudioGraph(output: .realtime)
        graph.enqueue(
            tone(3),
            sentence: SentenceID(bookID: UUID(), chapter: 0, index: 0)
        )
        graph.play()

        #expect(graph.state == .playing)
        #expect(graph.isEngineRunning)
        try await Task.sleep(for: .milliseconds(300))

        graph.pause()
        #expect(graph.state == .paused)
        #expect(graph.isEngineRunning)

        let pausedFrames = graph.audibleFrames ?? 0
        try await Task.sleep(for: .milliseconds(100))

        let startedAt = Date()
        graph.play()
        #expect(graph.state == .playing)

        var advanced = false
        while Date().timeIntervalSince(startedAt) < 1 {
            if let frames = graph.audibleFrames, frames > pausedFrames {
                advanced = true
                break
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        let resumeMilliseconds = Date().timeIntervalSince(startedAt) * 1_000
        print("T035_RESUME ms=\(String(format: "%.2f", resumeMilliseconds)) engine=\(graph.isEngineRunning)")

        #expect(advanced)
        #expect(resumeMilliseconds < 200)
        graph.reset()
    }
}
