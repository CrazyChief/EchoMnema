import AVFoundation

/// Gapless sentence playback. Buffers are scheduled ahead, so the player node
/// never waits at a sentence boundary, and `.dataPlayedBack` — not a timer —
/// says when a sentence has actually been heard. The engine is started once
/// and stays up across pauses; only the player node stops.
@MainActor
final class AudioGraph {
    enum State: Equatable {
        case idle
        case playing
        case paused
    }

    /// `offline` is the test seam: identical scheduling, rendered by hand.
    enum Output {
        case realtime
        case offline
    }

    enum GraphError: Error {
        case format
        case renderFailed
    }

    private struct Buffered {
        let id = UUID()
        let sentence: SentenceID
    }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private let output: Output
    private var setupError: Error?
    private var prepared = false

    private var generation = 0
    private var scheduled: [Buffered] = []
    private var elapsedBase: TimeInterval = 0
    private var playStartedAt: Date?

    private(set) var state: State = .idle

    /// Fires after a sentence has played back. The payload is the sentence
    /// that starts at that boundary, or `nil` when the queue ran out.
    var onBoundary: ((SentenceID?) -> Void)?
    var onError: ((Error) -> Void)?

    var scheduledSentenceCount: Int { scheduled.count }
    var isEngineRunning: Bool { engine.isRunning }

    /// The player node's own timeline, used to prove a resume actually
    /// advanced the graph rather than just flipping a flag.
    var audibleFrames: AVAudioFramePosition? {
        guard let render = player.lastRenderTime,
              let time = player.playerTime(forNodeTime: render)
        else { return nil }
        return time.sampleTime
    }

    var elapsedInCurrentSentence: TimeInterval {
        let running = playStartedAt.map { Date().timeIntervalSince($0) } ?? 0
        return max(0, elapsedBase + running)
    }

    init(output: Output = .realtime) {
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: TTSAudioFormat.sampleRate,
            channels: 1
        ) else {
            preconditionFailure("24 kHz mono PCM is always available")
        }
        self.output = output
        self.format = format

        // Attach now: `scheduleBuffer` requires a node already in a graph.
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        if output == .offline {
            do {
                try engine.enableManualRenderingMode(
                    .offline,
                    format: format,
                    maximumFrameCount: 4_096
                )
            } catch {
                setupError = error
            }
        }
        engine.prepare()
    }

    func enqueue(_ samples: [Float], sentence: SentenceID) {
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: format,
                  frameCapacity: AVAudioFrameCount(samples.count)
              ),
              let channel = buffer.floatChannelData?[0]
        else { return }

        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            guard let base = source.baseAddress else { return }
            channel.update(from: base, count: samples.count)
        }

        let token = generation
        let item = Buffered(sentence: sentence)
        scheduled.append(item)

        // Production advances on audible playback. Manual rendering has no
        // output device, so its equivalent boundary is when the frames render.
        let callback: AVAudioPlayerNodeCompletionCallbackType =
            output == .offline ? .dataRendered : .dataPlayedBack
        player.scheduleBuffer(buffer, completionCallbackType: callback) { [weak self] _ in
            let finishedAt = Date()
            Task { @MainActor in
                self?.playedBack(item.id, generation: token, at: finishedAt)
            }
        }
    }

    func play() {
        do {
            try prepare()
        } catch {
            onError?(error)
            return
        }
        guard !scheduled.isEmpty else { return }
        if !player.isPlaying {
            player.play()
        }
        if playStartedAt == nil {
            playStartedAt = Date()
        }
        state = .playing
    }

    /// Pause keeps the engine, its converters and every scheduled buffer alive.
    /// `play()` only restarts the player node, so the resume is not a cold start.
    func pause() {
        guard state == .playing else { return }
        if let started = playStartedAt {
            elapsedBase += Date().timeIntervalSince(started)
            playStartedAt = nil
        }
        player.pause()
        state = .paused
    }

    /// Seek, skip and voice changes. The one caller (the coordinator) is
    /// responsible for enqueueing the new window.
    func reset() {
        generation += 1
        player.stop()
        scheduled.removeAll()
        elapsedBase = 0
        playStartedAt = nil
        state = .idle
    }
    /// Replaces everything that has not started yet while keeping the finished
    /// boundary intact. Called from a boundary, so the buffer that was speaking
    /// has already played out; the queued successor is stopped and replaced.
    func replaceUpcoming(with samples: [Float], sentence: SentenceID) {
        let wasPlaying = state == .playing
        generation += 1
        player.stop()
        scheduled.removeAll()
        elapsedBase = 0
        playStartedAt = nil
        enqueue(samples, sentence: sentence)
        guard !scheduled.isEmpty else {
            state = .idle
            return
        }
        if wasPlaying {
            player.play()
            playStartedAt = Date()
            state = .playing
        } else {
            state = .paused
        }
    }

    private func prepare() throws {
        guard !prepared else { return }
        guard format.sampleRate > 0 else { throw GraphError.format }
        if let setupError { throw setupError }

        try engine.start()
        prepared = true
    }

    private func playedBack(_ id: UUID, generation token: Int, at finishedAt: Date) {
        guard token == generation,
              let index = scheduled.firstIndex(where: { $0.id == id })
        else { return }

        // Callbacks arrive in playback order; removing through `index` keeps
        // the queue correct even if one is coalesced away.
        scheduled.removeFirst(index + 1)
        elapsedBase = 0
        playStartedAt = state == .playing && !scheduled.isEmpty ? finishedAt : nil
        onBoundary?(scheduled.first?.sentence)
    }

    /// Manual rendering for tests and evidence. Returns each rendered buffer;
    /// the caller decides whether to inspect it or write it as a recording.
    func renderOffline(
        frames: AVAudioFrameCount,
        into sink: (AVAudioPCMBuffer) throws -> Void
    ) throws {
        guard output == .offline, engine.isRunning else { return }
        let capacity = min(frames, engine.manualRenderingMaximumFrameCount)
        guard capacity > 0,
              let buffer = AVAudioPCMBuffer(
                  pcmFormat: engine.manualRenderingFormat,
                  frameCapacity: capacity
              )
        else { throw GraphError.format }

        var remaining = frames
        var empty = 0
        while remaining > 0 {
            let request = min(capacity, remaining)
            switch try engine.renderOffline(request, to: buffer) {
            case .success:
                try sink(buffer)
                remaining -= buffer.frameLength
                empty = 0
            case .insufficientDataFromInputNode, .cannotDoInCurrentContext:
                empty += 1
                if empty > 1_000 { throw GraphError.renderFailed }
            case .error:
                throw GraphError.renderFailed
            @unknown default:
                throw GraphError.renderFailed
            }
        }
    }
}
