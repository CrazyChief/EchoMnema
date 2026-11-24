import Foundation

/// Piper VITS narration through sherpa-onnx. The framework emits the model's
/// native rate (22.05 kHz for the medium voices); this engine normalises to
/// the 24 kHz mono contract shared with the rest of the audio graph.
final class PiperEngine: TTSEngine {
    static let engineID = "piper"
    static let primaryModelID = "piper-uk-medium"
    static let englishModelID = "piper-en-medium"

    /// Stock voices have one model folder each; a custom Piper voice reuses the
    /// same loader by being installed under its own id (T049).
    struct ModelPaths {
        let primary: URL
        let english: URL?
    }

    private struct LoadedModel {
        let tts: SherpaOnnxOfflineTtsWrapper
        let sampleRate: Int
    }

    private struct VoiceConfig: Decodable {
        struct Audio: Decodable { let sample_rate: Int }
        struct Espeak: Decodable { let voice: String }
        let audio: Audio
        let espeak: Espeak
        let num_speakers: Int
        let speaker_id_map: [String: Int]
        /// `text` models feed characters straight into VITS; sherpa-onnx only
        /// learns that from ONNX metadata, which piper does not export.
        let phoneme_type: String?
    }

    private static let cacheLimit = 32
    private static let voiceGenders: [String: Voice.Gender] = [
        "lada": .female, "mykyta": .male, "tetiana": .female, "lessac": .female,
    ]

    private let paths: ModelPaths
    private let lock = NSLock()
    private var modelsByVoice: [String: LoadedModel] = [:]
    private var speakerByVoice: [String: Int] = [:]
    // shortcut: in-engine memo only, replaced by the disk audio cache in T034
    private var cache: [String: [Float]] = [:]
    private var cacheOrder: [String] = []

    private(set) var isLoaded = false
    /// Counts calls that actually reached sherpa; a repeat of the same
    /// sentence is answered from `cache` instead (see `cachedHitCount`).
    private(set) var synthesisCount = 0
    private(set) var cachedHitCount = 0

    var requiresModelID: String { Self.primaryModelID }

    init(modelDirectory: URL, englishModelDirectory: URL? = nil) {
        paths = ModelPaths(primary: modelDirectory, english: englishModelDirectory)
    }

    convenience init(storageRoot: URL = ModelRegistry.defaultStorageRoot) {
        self.init(
            modelDirectory: Self.installedDirectory(for: Self.primaryModelID, under: storageRoot),
            englishModelDirectory: Self.installedDirectory(for: Self.englishModelID, under: storageRoot)
        )
    }

    // MARK: - Load

    func load(progress: (Double) -> Void) async throws {
        try loadLocked(progress: progress)
    }

    private func loadLocked(progress: (Double) -> Void) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !isLoaded else { return }

        let primary = try loadModel(at: paths.primary, languageHint: "uk")
        progress(0.7)
        modelsByVoice.merge(primary.models) { current, _ in current }
        speakerByVoice.merge(primary.speakers) { current, _ in current }

        if let englishDirectory = paths.english {
            let english = try? loadModel(at: englishDirectory, languageHint: "en")
            if let english {
                modelsByVoice.merge(english.models) { current, _ in current }
                speakerByVoice.merge(english.speakers) { current, _ in current }
            }
        }

        // A model with no speaker map still needs a voice to select it.
        guard !modelsByVoice.isEmpty else {
            throw TTSEngineError.modelMissing(paths.primary.path)
        }
        progress(1)
        isLoaded = true
    }

    func unload() {
        lock.lock()
        defer { lock.unlock() }
        // Dropping the wrappers deinits them and frees the ONNX sessions.
        modelsByVoice.removeAll(keepingCapacity: false)
        speakerByVoice.removeAll(keepingCapacity: false)
        cache.removeAll(keepingCapacity: false)
        cacheOrder.removeAll(keepingCapacity: false)
        isLoaded = false
    }

    func voices() -> [Voice] {
        lock.lock()
        defer { lock.unlock() }
        return voicesLocked()
    }

    // MARK: - Synthesis

    func synthesize(_ text: String, voice: String, rate: Float) async throws -> [Float] {
        try synthesizeLocked(text, voice: voice, rate: rate)
    }

    private func synthesizeLocked(_ text: String, voice: String, rate: Float) throws -> [Float] {
        guard !text.isEmpty else { return [] }

        lock.lock()
        defer { lock.unlock() }
        guard isLoaded else { throw TTSEngineError.notLoaded }
        guard let model = modelsByVoice[voice], let sid = speakerByVoice[voice] else {
            throw TTSEngineError.unknownVoice(voice)
        }

        let speed = rate.isFinite ? min(max(rate, 0.25), 4) : 1
        let key = "\(voice)|\(speed)|\(text)"
        if let cached = cache[key] {
            cachedHitCount += 1
            return cached
        }

        synthesisCount += 1
        // sherpa's `speed` is the inverse of VITS lengthScale (speed 2 = half
        // the duration), which is exactly the requested rate semantics.
        let audio = model.tts.generate(text: text, sid: sid, speed: speed)
        let samples = audio.samples
        guard !samples.isEmpty else { return [] }
        let output = Self.resample(samples, from: model.sampleRate, to: Int(TTSAudioFormat.sampleRate))

        cache[key] = output
        cacheOrder.append(key)
        if cacheOrder.count > Self.cacheLimit {
            cache.removeValue(forKey: cacheOrder.removeFirst())
        }
        return output
    }

    // MARK: - Model folder

    /// Preset voices readable from the installed folder without loading ONNX.
    nonisolated static func catalog(storageRoot: URL = ModelRegistry.defaultStorageRoot) -> [Voice] {
        var found: [String: Voice] = [:]
        for modelID in [primaryModelID, englishModelID] {
            let directory = installedDirectory(for: modelID, under: storageRoot)
            let files = (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            )) ?? []
            guard let onnx = files.first(where: { $0.pathExtension == "onnx" }) else { continue }
            let languageHint = modelID.split(separator: "-").dropFirst().first.map(String.init) ?? "en"
            let config = (try? JSONDecoder().decode(
                VoiceConfig.self,
                from: Data(contentsOf: onnx.appendingPathExtension("json"))
            )) ?? VoiceConfig(
                audio: .init(sample_rate: Int(TTSAudioFormat.sampleRate)),
                espeak: .init(voice: languageHint),
                num_speakers: 1,
                speaker_id_map: [:],
                phoneme_type: nil
            )
            let language = languageCode(from: config.espeak.voice, fallback: languageHint)
            let nameParts = onnx.deletingPathExtension().lastPathComponent.components(separatedBy: "-")
            let slug = nameParts.count > 1 ? nameParts[nameParts.count - 2] : (nameParts.first ?? "voice")
            let names = config.speaker_id_map.isEmpty ? [slug] : Array(config.speaker_id_map.keys)
            for name in names {
                let id = "\(language)-\(name)"
                found[id] = Voice(
                    id: id,
                    name: name.prefix(1).uppercased() + name.dropFirst(),
                    language: language,
                    gender: voiceGenders[name] ?? .neutral
                )
            }
        }
        return found.values.sorted { $0.id < $1.id }
    }

    private struct LoadedVoices {
        let models: [String: LoadedModel]
        let speakers: [String: Int]
    }

    private func loadModel(at directory: URL, languageHint: String) throws -> LoadedVoices {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        guard let onnx = files.first(where: { $0.pathExtension == "onnx" }) else {
            throw TTSEngineError.modelMissing(directory.path)
        }

        let configURL = onnx.appendingPathExtension("json")
        let config = (try? JSONDecoder().decode(VoiceConfig.self, from: Data(contentsOf: configURL)))
            ?? VoiceConfig(audio: .init(sample_rate: Int(TTSAudioFormat.sampleRate)), espeak: .init(voice: languageHint), num_speakers: 1, speaker_id_map: [:], phoneme_type: nil)
        let language = Self.languageCode(from: config.espeak.voice, fallback: languageHint)
        if config.phoneme_type == "text" {
            try ensurePiperTextMetadata(
                on: onnx,
                sampleRate: config.audio.sample_rate,
                speakers: config.num_speakers,
                language: language
            )
        }

        let tokens = directory.appendingPathComponent("tokens.txt")
        let tokenPath = FileManager.default.fileExists(atPath: tokens.path)
            ? tokens
            : Bundle.main.url(forResource: "piper-\(language)-tokens", withExtension: "txt")
        guard let tokenPath else { throw TTSEngineError.modelMissing("tokens.txt") }

        let dataDir = directory.appendingPathComponent("espeak-ng-data", isDirectory: true)
        let dataPath = FileManager.default.fileExists(atPath: dataDir.path)
            ? dataDir
            : Bundle.main.url(forResource: "espeak-ng-data", withExtension: nil)
        guard let dataPath else { throw TTSEngineError.modelMissing("espeak-ng-data") }

        let vits = sherpaOnnxOfflineTtsVitsModelConfig(
            model: onnx.path,
            tokens: tokenPath.path,
            dataDir: dataPath.path
        )
        let modelConfig = sherpaOnnxOfflineTtsModelConfig(vits: vits, numThreads: 2)
        var configTts = sherpaOnnxOfflineTtsConfig(model: modelConfig)
        let tts = SherpaOnnxOfflineTtsWrapper(config: &configTts)
        guard tts.tts != nil else { throw TTSEngineError.modelMissing(onnx.path) }

        let loaded = LoadedModel(tts: tts, sampleRate: config.audio.sample_rate)
        let nameParts = onnx.deletingPathExtension().lastPathComponent.components(separatedBy: "-")
        let slug = nameParts.count > 1 ? nameParts[nameParts.count - 2] : (nameParts.first ?? "voice")

        var models: [String: LoadedModel] = [:]
        var speakers: [String: Int] = [:]
        if config.speaker_id_map.isEmpty {
            let id = "\(language)-\(slug)"
            models[id] = loaded
            speakers[id] = 0
        } else {
            for (name, sid) in config.speaker_id_map {
                let id = "\(language)-\(name)"
                models[id] = loaded
                speakers[id] = sid
            }
        }
        return LoadedVoices(models: models, speakers: speakers)
    }

    private func voicesLocked() -> [Voice] {
        modelsByVoice.keys.sorted().map { id in
            let name = id.split(separator: "-", maxSplits: 1).last.map(String.init) ?? id
            let language = id.split(separator: "-").first.map(String.init) ?? "en"
            return Voice(
                id: id,
                name: name.prefix(1).uppercased() + name.dropFirst(),
                language: language,
                gender: Self.voiceGenders[name] ?? .neutral
            )
        }
    }

    private static func languageCode(from espeakVoice: String, fallback: String) -> String {
        let code = espeakVoice.split(separator: "-").first.map(String.init) ?? fallback
        return code.isEmpty ? fallback : code
    }

    private static func installedDirectory(for id: String, under root: URL) -> URL {
        let base = root.appendingPathComponent(id, isDirectory: true)
        let versions = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil))?
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
        return versions.first(where: { version in
            let files = (try? FileManager.default.contentsOfDirectory(at: version, includingPropertiesForKeys: nil)) ?? []
            return files.contains { $0.pathExtension == "onnx" }
        }) ?? base
    }

    /// piper's text model stores Cyrillic characters in `tokens.txt` but its
    /// ONNX export carries no frontend metadata, so sherpa-onnx uses espeak and
    /// drops every phoneme. Piper also inserts a PAD after every character and
    /// wraps the sentence in BOS/EOS. A ModelProto is protobuf: these
    /// `metadata_props` entries (field 14) append without touching existing
    /// bytes.
    private func ensurePiperTextMetadata(on onnx: URL, sampleRate: Int, speakers: Int, language: String) throws {
        let data = try Data(contentsOf: onnx, options: .mappedIfSafe)
        guard data.range(of: Data("frontend".utf8)) == nil else { return }

        let metadata = [
            ("frontend", "characters"),
            ("sample_rate", "\(sampleRate)"),
            ("n_speakers", "\(speakers)"),
            ("language", language),
            ("comment", "piper"),
            ("add_blank", "1"),
            ("blank_id", "0"),
            ("bos_id", "1"),
            ("eos_id", "2"),
            ("use_eos_bos", "1"),
        ]
        var fields = Data()
        for (key, value) in metadata {
            var entry = Data([0x0A, UInt8(key.utf8.count)])
            entry.append(contentsOf: Data(key.utf8))
            entry.append(contentsOf: [0x12, UInt8(value.utf8.count)])
            entry.append(contentsOf: Data(value.utf8))
            fields.append(contentsOf: [0x72, UInt8(entry.count)])
            fields.append(entry)
        }

        let handle = try FileHandle(forWritingTo: onnx)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: fields)
    }

    /// Linear interpolation is enough for 22.05 → 24 kHz speech and avoids an
    /// AVAudioConverter graph for a buffer that never leaves memory.
    static func resample(_ input: [Float], from source: Int, to target: Int) -> [Float] {
        guard source > 0, target > 0, !input.isEmpty, source != target else { return input }
        let count = Int((Double(input.count) * Double(target) / Double(source)).rounded())
        guard count > 0 else { return [] }
        let step = Double(source) / Double(target)
        var output = [Float](repeating: 0, count: count)
        for index in 0..<count {
            let position = Double(index) * step
            let lower = min(Int(position), input.count - 1)
            let upper = min(lower + 1, input.count - 1)
            let fraction = Float(position - Double(lower))
            output[index] = input[lower] + (input[upper] - input[lower]) * fraction
        }
        return output
    }
}
