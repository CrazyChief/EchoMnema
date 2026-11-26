import Foundation

/// Deterministic engine for tests and previews: no model, no ONNX.
/// One character is 50 ms of a sine burst at rate 1, so a longer sentence
/// always produces a longer buffer.
final class FakeTTSEngine: TTSEngine {
    static let engineID = "fake"
    static let defaultVoiceID = "fake-en"
    static let sampleRate = TTSAudioFormat.sampleRate

    private static let availableVoices = [
        Voice(id: defaultVoiceID, name: "Fake English", language: "en", gender: .female),
        Voice(id: "fake-uk", name: "Fake Ukrainian", language: "uk", gender: .female),
    ]

    private(set) var isLoaded = false
    private(set) var allocatedSampleCount = 0
    private var model: [Float] = []

    var requiresModelID: String { "fake" }

    func load(progress: (Double) -> Void) async throws {
        guard !isLoaded else { return }
        progress(0.5)
        model = Array(repeating: 0, count: 1_024)
        allocatedSampleCount = model.count
        progress(1)
        isLoaded = true
    }

    func unload() {
        model.removeAll(keepingCapacity: false)
        allocatedSampleCount = 0
        isLoaded = false
    }

    func voices() -> [Voice] {
        Self.availableVoices
    }

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        guard isLoaded else { throw TTSEngineError.notLoaded }
        guard Self.availableVoices.contains(where: { $0.id == voice }) else {
            throw TTSEngineError.unknownVoice(voice)
        }

        let speed = rate.isFinite ? min(max(rate, 0.25), 4) : 1
        let sampleCount = Int((Double(text.count) * 0.05 / Double(speed) * Self.sampleRate).rounded())
        guard sampleCount > 0 else { return [] }

        let frequency = voice == "fake-uk" ? 320.0 : 440.0
        let step = 2 * Double.pi * frequency / Self.sampleRate
        return (0..<sampleCount).map { Float(sin(Double($0) * step) * 0.25) }
    }
}
