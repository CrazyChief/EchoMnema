import Foundation

/// A voice advertised by a TTS engine. `language` is a BCP-47 code.
struct Voice: Identifiable, Hashable, Codable, Sendable {
    enum Gender: String, Codable, Sendable, CaseIterable {
        case female
        case male
        case neutral
    }

    let id: String
    let name: String
    let language: String
    let gender: Gender
}

/// Errors every engine reports through the shared protocol.
enum TTSEngineError: Error, Equatable {
    case notLoaded
    case unknownVoice(String)
    case modelMissing(String)
}

/// Every engine emits 24 kHz mono PCM, ready for the audio graph.
enum TTSAudioFormat {
    static let sampleRate: Double = 24_000
}

/// The seam between narration and any TTS runtime (`docs/01-architecture.md` §6).
protocol TTSEngine: AnyObject {
    static var engineID: String { get }
    var requiresModelID: String { get }
    func load(progress: (Double) -> Void) async throws
    func unload()
    func voices() -> [Voice]
    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] // 24 kHz mono
}
extension TTSEngine {
    static var displayName: String { engineID.capitalized }
}

/// Supertonic is the primary narrator; an install without its model still
/// narrates through Piper instead of failing the session.
enum TTSEngineLoader {
    static func load(
        _ primary: TTSEngine,
        fallback: () -> TTSEngine,
        progress: (Double) -> Void = { _ in }
    ) async throws -> (engine: TTSEngine, usedFallback: Bool) {
        do {
            try await primary.load(progress: progress)
            return (primary, false)
        } catch {
            let replacement = fallback()
            try await replacement.load(progress: progress)
            return (replacement, true)
        }
    }
}
