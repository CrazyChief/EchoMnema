import Foundation
import UIKit

/// Supertonic 3 narration through ONNX Runtime. The model is four ONNX graphs
/// plus a per-voice style tensor; inference is the reference flow ported from
/// the archived `ios/ExampleiOSApp/TTSService.swift` and `swift/Sources/Helper.swift`.
/// The model is language-agnostic but each voice advertises a language hint, and
/// inline expression tags (`<laugh>`, `<breath>`, `<sigh>`) pass through the
/// normaliser unchanged.
final class SupertonicEngine: TTSEngine {
    static let engineID = "supertonic"
    static let primaryModelID = "supertonic-3"
    static let supportedLanguages = ["uk", "en"]
    static let expressionTags = ["<laugh>", "<breath>", "<sigh>"]

    private struct Preset {
        let style: String
        let gender: Voice.Gender
    }

    private static let presets: [Preset] = [
        .init(style: "F1", gender: .female),
        .init(style: "F2", gender: .female),
        .init(style: "F3", gender: .female),
        .init(style: "F4", gender: .female),
        .init(style: "F5", gender: .female),
        .init(style: "M1", gender: .male),
        .init(style: "M2", gender: .male),
        .init(style: "M3", gender: .male),
        .init(style: "M4", gender: .male),
        .init(style: "M5", gender: .male),
    ]

    private struct Config: Decodable {
        struct AudioEncoder: Decodable {
            let sample_rate: Int
            let base_chunk_size: Int
        }
        struct Latent: Decodable {
            let chunk_compress_factor: Int
            let latent_dim: Int
        }
        let ae: AudioEncoder
        let ttl: Latent
    }

    private struct VoiceStyle: Decodable {
        struct Component: Decodable {
            let data: [[[Float]]]
            let dims: [Int]
        }
        let style_ttl: Component
        let style_dp: Component
    }

    private struct Style {
        let ttl: ORTValue
        let dp: ORTValue
    }

    private struct Loaded {
        let env: ORTEnv
        let duration: ORTSession
        let textEncoder: ORTSession
        let vectorEstimator: ORTSession
        let vocoder: ORTSession
        let indexer: [Int64]
        let config: Config
        let styles: [String: Style]
        var sampleRate: Int { config.ae.sample_rate }
    }

    private static let inferenceSteps = 8
    private static let maxChunkLength = 250
    private static let chunkSilence: Float = 0.15

    private let modelDirectory: URL
    private let lock = NSLock()
    private var loaded: Loaded?
    private var memoryWarningToken: NSObjectProtocol?
    private(set) var synthesisCount = 0

    var requiresModelID: String { Self.primaryModelID }

    init(modelDirectory: URL) {
        self.modelDirectory = modelDirectory
    }

    convenience init(storageRoot: URL = ModelRegistry.defaultStorageRoot) {
        #if DEBUG
        // Evidence hook: point the app at a missing folder to exercise fallback.
        if let override = ProcessInfo.processInfo.environment["BOOKREADER_SUPERTONIC_MODEL_ROOT"] {
            self.init(modelDirectory: URL(fileURLWithPath: override))
            return
        }
        #endif
        self.init(modelDirectory: Self.installedDirectory(under: storageRoot))
    }

    deinit {
        unload()
    }

    // MARK: - Load

    func load(progress: (Double) -> Void) async throws {
        try loadLocked(progress: progress)
    }

    private func loadLocked(progress: (Double) -> Void) throws {
        lock.lock()
        defer { lock.unlock() }
        guard loaded == nil else { return }

        let onnx = modelDirectory.appendingPathComponent("onnx", isDirectory: true)
        let configData = try Data(contentsOf: onnx.appendingPathComponent("tts.json"))
        let config = try JSONDecoder().decode(Config.self, from: configData)
        progress(0.05)

        let env = try ORTEnv(loggingLevel: .warning)
        let options = try ORTSessionOptions()
        try options.setIntraOpNumThreads(2)
        let duration = try session(onnx.appendingPathComponent("duration_predictor.onnx"), env, options)
        progress(0.25)
        let textEncoder = try session(onnx.appendingPathComponent("text_encoder.onnx"), env, options)
        progress(0.45)
        let vectorEstimator = try session(onnx.appendingPathComponent("vector_estimator.onnx"), env, options)
        progress(0.8)
        let vocoder = try session(onnx.appendingPathComponent("vocoder.onnx"), env, options)
        progress(0.95)

        let indexerData = try Data(contentsOf: onnx.appendingPathComponent("unicode_indexer.json"))
        let indexer = try JSONDecoder().decode([Int64].self, from: indexerData)

        var styles: [String: Style] = [:]
        for preset in Self.presets {
            let url = modelDirectory
                .appendingPathComponent("voice_styles", isDirectory: true)
                .appendingPathComponent("\(preset.style).json")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            styles[preset.style] = try loadStyle(at: url)
        }
        guard !styles.isEmpty else {
            throw TTSEngineError.modelMissing(modelDirectory.appendingPathComponent("voice_styles").path)
        }

        loaded = Loaded(
            env: env,
            duration: duration,
            textEncoder: textEncoder,
            vectorEstimator: vectorEstimator,
            vocoder: vocoder,
            indexer: indexer,
            config: config,
            styles: styles
        )
        observeMemoryWarnings()
        progress(1)
    }

    func unload() {
        lock.lock()
        defer { lock.unlock() }
        removeMemoryWarningObserver()
        loaded = nil
    }

    private func observeMemoryWarnings() {
        guard memoryWarningToken == nil else { return }
        memoryWarningToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            self?.unload()
        }
    }

    private func removeMemoryWarningObserver() {
        if let token = memoryWarningToken {
            NotificationCenter.default.removeObserver(token)
            memoryWarningToken = nil
        }
    }

    private func session(_ url: URL, _ env: ORTEnv, _ options: ORTSessionOptions) throws -> ORTSession {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw TTSEngineError.modelMissing(url.path)
        }
        return try ORTSession(env: env, modelPath: url.path, sessionOptions: options)
    }

    private func loadStyle(at url: URL) throws -> Style {
        let style = try JSONDecoder().decode(VoiceStyle.self, from: Data(contentsOf: url))
        let ttl = try tensor(style.style_ttl.data.flatMap { $0.flatMap { $0 } }, shape: style.style_ttl.dims)
        let dp = try tensor(style.style_dp.data.flatMap { $0.flatMap { $0 } }, shape: style.style_dp.dims)
        return Style(ttl: ttl, dp: dp)
    }

    // MARK: - Voices

    /// Preset voices available without loading ONNX, so Settings can list them.
    nonisolated static func catalog(storageRoot: URL = ModelRegistry.defaultStorageRoot) -> [Voice] {
        let directory = installedDirectory(under: storageRoot)
        let styles = (try? FileManager.default.contentsOfDirectory(
            at: directory.appendingPathComponent("voice_styles", isDirectory: true),
            includingPropertiesForKeys: nil
        )) ?? []
        let available = Set(styles.map { $0.deletingPathExtension().lastPathComponent })
        return supportedLanguages.flatMap { language in
            presets.compactMap { preset in
                guard available.contains(preset.style) else { return nil }
                return Voice(
                    id: "\(language)-\(preset.style)",
                    name: preset.style,
                    language: language,
                    gender: preset.gender
                )
            }
        }
    }

    func voices() -> [Voice] {
        lock.lock()
        defer { lock.unlock() }
        guard let loaded else { return [] }
        let available = Set(loaded.styles.keys)
        return Self.supportedLanguages.flatMap { language in
            Self.presets.compactMap { preset in
                guard available.contains(preset.style) else { return nil }
                return Voice(
                    id: "\(language)-\(preset.style)",
                    name: preset.style,
                    language: language,
                    gender: preset.gender
                )
            }
        }
    }

    // MARK: - Synthesis

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        try synthesizeLocked(text, voice: voice, rate: rate)
    }

    private func synthesizeLocked(_ text: String, voice: String, rate: Float) throws -> [Float] {
        guard !text.isEmpty else { return [] }

        lock.lock()
        defer { lock.unlock() }
        guard let loaded else { throw TTSEngineError.notLoaded }
        guard let target = Self.parse(voice: voice), let style = loaded.styles[target.style] else {
            throw TTSEngineError.unknownVoice(voice)
        }

        let speed = rate.isFinite ? min(max(rate, 0.25), 4) : 1
        let chunks = SentenceChunker.chunks(of: text, limit: Self.maxChunkLength)
        var output: [Float] = []
        for (index, chunk) in chunks.enumerated() {
            let samples = try infer(
                chunk,
                language: target.language,
                style: style,
                speed: speed,
                loaded: loaded
            )
            if index > 0 {
                output.append(contentsOf: [Float](
                    repeating: 0,
                    count: Int(Self.chunkSilence * Float(loaded.sampleRate))
                ))
            }
            output.append(contentsOf: samples)
        }
        synthesisCount += 1
        return PiperEngine.resample(output, from: loaded.sampleRate, to: Int(TTSAudioFormat.sampleRate))
    }

    private func infer(
        _ text: String,
        language: String,
        style: Style,
        speed: Float,
        loaded: Loaded
    ) throws -> [Float] {
        let processed = Self.preprocess(text, language: language)
        let scalars = processed.unicodeScalars.map { Int64($0.value) }
        let ids = scalars.map { value in
            value >= 0 && value < Int64(loaded.indexer.count) ? loaded.indexer[Int(value)] : -1
        }
        guard !ids.isEmpty else { return [] }
        let textIds = try int64Tensor(ids, shape: [1, ids.count])
        let textMask = try tensor([Float](repeating: 1, count: ids.count), shape: [1, 1, ids.count])

        let dp = try loaded.duration.run(
            withInputs: ["text_ids": textIds, "style_dp": style.dp, "text_mask": textMask],
            outputNames: ["duration"],
            runOptions: nil
        )
        var duration = try floats(from: dp["duration"]!)
        for index in duration.indices {
            duration[index] /= speed
        }

        let encoded = try loaded.textEncoder.run(
            withInputs: ["text_ids": textIds, "style_ttl": style.ttl, "text_mask": textMask],
            outputNames: ["text_emb"],
            runOptions: nil
        )
        guard let textEmb = encoded["text_emb"] else { throw TTSEngineError.notLoaded }

        let config = loaded.config
        let maxDuration = duration.max() ?? 0
        let maxSamples = Int(maxDuration * Float(loaded.sampleRate))
        let latentLengths = duration.map { Int($0 * Float(loaded.sampleRate)) }
        let chunkSize = config.ae.base_chunk_size * config.ttl.chunk_compress_factor
        let latentLength = max(1, (maxSamples + chunkSize - 1) / chunkSize)
        let latentDim = config.ttl.latent_dim * config.ttl.chunk_compress_factor
        var latent = Self.sampleLatent(
            dimension: latentDim,
            length: latentLength,
            activeLength: max(1, (latentLengths[0] + chunkSize - 1) / chunkSize)
        )
        let latentMask = try tensor(
            Self.mask(length: latentLength, active: max(1, (latentLengths[0] + chunkSize - 1) / chunkSize)),
            shape: [1, 1, latentLength]
        )
        let totalStep = try tensor([Float(Self.inferenceSteps)], shape: [1])

        for step in 0..<Self.inferenceSteps {
            let currentStep = try tensor([Float(step)], shape: [1])
            let x = try tensor(latent, shape: [1, latentDim, latentLength])
            let denoised = try loaded.vectorEstimator.run(
                withInputs: [
                    "noisy_latent": x,
                    "text_emb": textEmb,
                    "style_ttl": style.ttl,
                    "latent_mask": latentMask,
                    "text_mask": textMask,
                    "current_step": currentStep,
                    "total_step": totalStep,
                ],
                outputNames: ["denoised_latent"],
                runOptions: nil
            )
            guard let value = denoised["denoised_latent"] else { throw TTSEngineError.notLoaded }
            latent = try floats(from: value)
        }

        let finalLatent = try tensor(latent, shape: [1, latentDim, latentLength])
        let wav = try loaded.vocoder.run(
            withInputs: ["latent": finalLatent],
            outputNames: ["wav_tts"],
            runOptions: nil
        )
        guard let wavValue = wav["wav_tts"] else { throw TTSEngineError.notLoaded }
        var samples = try floats(from: wavValue)
        let expected = min(Int(duration[0] * Float(loaded.sampleRate)), samples.count)
        if expected > 0 {
            samples = Array(samples.prefix(expected))
        }
        return samples
    }

    // MARK: - Tensors

    private func tensor(_ values: [Float], shape: [Int]) throws -> ORTValue {
        var copy = values
        let data = NSMutableData(bytes: &copy, length: copy.count * MemoryLayout<Float>.size)
        return try ORTValue(tensorData: data, elementType: .float, shape: shape.map(NSNumber.init))
    }

    private func int64Tensor(_ values: [Int64], shape: [Int]) throws -> ORTValue {
        var copy = values
        let data = NSMutableData(bytes: &copy, length: copy.count * MemoryLayout<Int64>.size)
        return try ORTValue(tensorData: data, elementType: .int64, shape: shape.map(NSNumber.init))
    }

    private func floats(from value: ORTValue) throws -> [Float] {
        let data = try value.tensorData() as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    // MARK: - Reference flow

    private static func parse(voice: String) -> (language: String, style: String)? {
        let parts = voice.split(separator: "-", maxSplits: 1).map(String.init)
        guard parts.count == 2, supportedLanguages.contains(parts[0]), presets.contains(where: { $0.style == parts[1] }) else {
            return nil
        }
        return (parts[0], parts[1])
    }

    /// Reference `preprocessText`: NFKD, symbol cleanup, punctuation spacing and
    /// a `<lang>` wrapper. Expression tags survive because they contain no
    /// characters this function rewrites.
    static func preprocess(_ text: String, language: String) -> String {
        let tag = supportedLanguages.contains(language) ? language : "na"
        var text = text.decomposedStringWithCompatibilityMapping
        text = text.unicodeScalars.filter { scalar in
            let value = scalar.value
            return !((value >= 0x1F600 && value <= 0x1F64F) ||
                (value >= 0x1F300 && value <= 0x1F5FF) ||
                (value >= 0x1F680 && value <= 0x1F6FF) ||
                (value >= 0x1F700 && value <= 0x1F77F) ||
                (value >= 0x1F780 && value <= 0x1F7FF) ||
                (value >= 0x1F800 && value <= 0x1F8FF) ||
                (value >= 0x1F900 && value <= 0x1F9FF) ||
                (value >= 0x1FA00 && value <= 0x1FA6F) ||
                (value >= 0x1FA70 && value <= 0x1FAFF) ||
                (value >= 0x2600 && value <= 0x26FF) ||
                (value >= 0x2700 && value <= 0x27BF) ||
                (value >= 0x1F1E6 && value <= 0x1F1FF))
        }.map(String.init).joined()

        let replacements: [String: String] = [
            "–": "-", "‑": "-", "—": "-", "_": " ",
            "\u{201C}": "\"", "\u{201D}": "\"", "\u{2018}": "'", "\u{2019}": "'",
            "´": "'", "`": "'", "[": " ", "]": " ", "|": " ", "/": " ", "#": " ",
            "→": " ", "←": " ", "@": " at ", "e.g.,": "for example, ", "i.e.,": "that is, ",
        ]
        for (old, new) in replacements {
            text = text.replacingOccurrences(of: old, with: new)
        }
        for symbol in ["♥", "☆", "♡", "©", "\\"] {
            text = text.replacingOccurrences(of: symbol, with: "")
        }
        for (old, new) in [" ,": ",", " .": ".", " !": "!", " ?": "?", " ;": ";", " :": ":", " '": "'"] {
            text = text.replacingOccurrences(of: old, with: new)
        }
        while text.contains("\"\"") { text = text.replacingOccurrences(of: "\"\"", with: "\"") }
        while text.contains("''") { text = text.replacingOccurrences(of: "''", with: "'") }
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty,
           text.range(of: "[.!?;:,'\"\u{201C}\u{201D}\u{2018}\u{2019})\\]}…。」』】〉》›»]$", options: .regularExpression) == nil {
            text += "."
        }
        return "<\(tag)>\(text)</\(tag)>"
    }

    private static func sampleLatent(dimension: Int, length: Int, activeLength: Int) -> [Float] {
        var output = [Float](repeating: 0, count: dimension * length)
        for row in 0..<dimension {
            let offset = row * length
            for column in 0..<min(activeLength, length) {
                let u1 = Float.random(in: 0.0001...1.0)
                let u2 = Float.random(in: 0.0...1.0)
                output[offset + column] = sqrt(-2 * log(u1)) * cos(2 * Float.pi * u2)
            }
        }
        return output
    }

    private static func mask(length: Int, active: Int) -> [Float] {
        (0..<length).map { $0 < active ? 1 : 0 }
    }

    private static func installedDirectory(under root: URL) -> URL {
        let base = root.appendingPathComponent(primaryModelID, isDirectory: true)
        let candidates = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil))?
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
        return candidates.first(where: {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("onnx/tts.json").path)
        }) ?? base
    }
}
