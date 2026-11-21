import Foundation
import Testing
import UIKit
@testable import BookReader

private enum SupertonicFixture {
    static let root: URL? = locate()

    static var isAvailable: Bool { root != nil }

    private static func locate() -> URL? {
        if let override = ProcessInfo.processInfo.environment["SUPERTONIC_MODEL_ROOT"] {
            let candidate = URL(fileURLWithPath: override)
            if hasModel(candidate) { return candidate }
        }
        let installed = ModelRegistry.defaultStorageRoot.appendingPathComponent("supertonic-3")
        if hasModel(installed) { return installed }
        if let version = (try? FileManager.default.contentsOfDirectory(at: installed, includingPropertiesForKeys: nil))?
            .first(where: hasModel) {
            return version
        }
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("debug/models/supertonic-3")
        return hasModel(repository) ? repository : nil
    }

    private static func hasModel(_ directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("onnx/tts.json").path)
    }
}

private func supertonicRMS(_ samples: [Float]) -> Double {
    guard !samples.isEmpty else { return 0 }
    let sum = samples.reduce(0.0) { $0 + Double($1) * Double($1) }
    return (sum / Double(samples.count)).squareRoot()
}

private func writeSupertonicWave(_ samples: [Float], to url: URL, sampleRate: UInt32 = 24_000) throws {
    let dataBytes = UInt32(samples.count * 2)
    var data = Data()
    func append<T>(_ value: T) { withUnsafeBytes(of: value) { data.append(contentsOf: $0) } }
    data.append(contentsOf: Array("RIFF".utf8))
    append(UInt32(36) + dataBytes)
    data.append(contentsOf: Array("WAVEfmt ".utf8))
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(sampleRate)
    append(sampleRate * 2)
    append(UInt16(2))
    append(UInt16(16))
    data.append(contentsOf: Array("data".utf8))
    append(dataBytes)
    for sample in samples {
        append(Int16(max(-1, min(1, sample)) * Float(Int16.max)))
    }
    try data.write(to: url)
}

private final class FailingEngine: TTSEngine {
    static let engineID = "failing"
    var requiresModelID: String { "failing" }
    func load(progress: (Double) -> Void) async throws { throw TTSEngineError.modelMissing("failing") }
    func unload() {}
    func voices() -> [Voice] { [] }
    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] { [] }
}

@Suite("Supertonic engine", .serialized)
struct SupertonicEngineTests {
    private func makeEngine() throws -> SupertonicEngine {
        SupertonicEngine(modelDirectory: try #require(SupertonicFixture.root))
    }

    @Test func expressionTagsSurvivePreprocessing() {
        let processed = SupertonicEngine.preprocess("She laughed <laugh> and sighed <sigh>.", language: "en")
        #expect(processed.hasPrefix("<en>"))
        #expect(processed.hasSuffix("</en>"))
        #expect(processed.contains("<laugh>"))
        #expect(processed.contains("<sigh>"))
    }

    @Test func fallbackLoadsSecondaryEngineWhenPrimaryThrows() async throws {
        let result = try await TTSEngineLoader.load(FailingEngine()) { FakeTTSEngine() }
        #expect(result.usedFallback)
        #expect(type(of: result.engine).engineID == FakeTTSEngine.engineID)
    }

    @Test(.enabled(if: SupertonicFixture.isAvailable))
    func exposesTenPresetStylesInUkrainianAndEnglish() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        defer { engine.unload() }

        let voices = engine.voices()
        #expect(voices.filter { $0.language == "uk" }.count == 10)
        #expect(voices.filter { $0.language == "en" }.count == 10)
        #expect(Set(voices.map(\.id)).isSuperset(of: ["uk-M1", "uk-F1", "en-M1", "en-F1"]))
    }

    @Test(.enabled(if: SupertonicFixture.isAvailable))
    func ukrainianAndEnglishSynthesiseWithFirstAudioUnderOneAndAHalfSeconds() async throws {
        let engine = try makeEngine()
        let loadStart = Date()
        try await engine.load { _ in }
        let loadSeconds = Date().timeIntervalSince(loadStart)

        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("t038-supertonic", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        var firstSeconds: [String: Double] = [:]
        for (language, voice, text) in [
            ("uk", "uk-M1", "Сьогодні гарна погода, і небо ясне."),
            ("en", "en-F1", "The morning light came slowly over the hills."),
        ] {
            let start = Date()
            let audio = try await engine.synthesize(text, voice: voice, rate: 1)
            let seconds = Date().timeIntervalSince(start)
            firstSeconds[language] = seconds
            let duration = Double(audio.count) / TTSAudioFormat.sampleRate
            #expect(!audio.isEmpty, "\(language) produced no audio")
            #expect(duration > 0.4 && duration < 20, "\(language) lasted \(duration)s")
            #expect(supertonicRMS(audio) > 0.001, "\(language) is silent")
            try writeSupertonicWave(audio, to: folder.appendingPathComponent("\(language)-0.wav"))
        }

        print("T038 load=\(String(format: "%.3f", loadSeconds))s")
        print("T038 first_uk=\(String(format: "%.3f", firstSeconds["uk"] ?? -1))s")
        print("T038 first_en=\(String(format: "%.3f", firstSeconds["en"] ?? -1))s")
        print("T038_AUDIO_DIR=\(folder.path)")
        for (language, seconds) in firstSeconds {
            #expect(seconds < 1.5, "\(language) first audio took \(seconds)s")
        }
    }

    @Test(.enabled(if: SupertonicFixture.isAvailable))
    func rateScalesDurationAndUnloadReleasesTheModel() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        let sentence = "Вона читає книгу біля вікна."
        let normal = try await engine.synthesize(sentence, voice: "uk-F1", rate: 1)
        let half = try await engine.synthesize(sentence, voice: "uk-F1", rate: 0.5)
        let double = try await engine.synthesize(sentence, voice: "uk-F1", rate: 2)
        #expect(half.count > normal.count && normal.count > double.count)

        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        #expect(engine.voices().isEmpty)
        await #expect(throws: TTSEngineError.notLoaded) {
            _ = try await engine.synthesize(sentence, voice: "uk-F1", rate: 1)
        }
    }
}
