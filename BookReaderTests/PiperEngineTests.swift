import Foundation
import Testing
@testable import BookReader

private enum PiperFixture {
    /// Simulator runs can read the repository; device runs use an installed
    /// model (or `PIPER_MODEL_ROOT` pointing at one on the device).
    static let ukrainian: URL? = locate("piper-uk-medium")
    static let english: URL? = locate("piper-en-medium")
    /// A fine-tuned voice installed under its own id for the T047 gate.
    static let custom: URL? = locate("piper-uk-custom")

    static var isAvailable: Bool { ukrainian != nil && english != nil }

    private static func locate(_ id: String) -> URL? {
        if let override = ProcessInfo.processInfo.environment["PIPER_MODEL_ROOT"] {
            let candidate = URL(fileURLWithPath: override).appendingPathComponent(id)
            if hasONNX(candidate) { return candidate }
        }
        let installed = ModelRegistry.defaultStorageRoot.appendingPathComponent(id)
        if hasONNX(installed) { return installed }
        if let version = (try? FileManager.default.contentsOfDirectory(at: installed, includingPropertiesForKeys: nil))?
            .first(where: hasONNX) {
            return version
        }
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("debug/models")
            .appendingPathComponent(id)
        return hasONNX(repository) ? repository : nil
    }

    private static func hasONNX(_ directory: URL) -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.contains { $0.pathExtension == "onnx" }
    }
}

private let ukrainianSentences = [
    "Сьогодні гарна погода, і небо ясне.",
    "Вона читає книгу біля вікна.",
    "Діти граються у саду до вечора.",
    "Мій брат живе в Києві вже десять років.",
    "На столі стояла чашка гарячого чаю.",
    "Ми вирушимо в дорогу рано вранці.",
    "Ця історія починається зовсім несподівано.",
    "Він уважно слухав кожне слово.",
    "Осінь принесла холодний вітер і дощ.",
    "Дякую вам за допомогу та підтримку.",
]

private let englishSentences = [
    "The morning light came slowly over the hills.",
    "She opened the book and began to read aloud.",
    "We walked through the garden until sunset.",
    "He has lived in this city for ten years.",
    "A cup of hot tea stood on the table.",
    "They will leave for the journey at dawn.",
    "This story begins in a most unexpected way.",
    "She listened carefully to every single word.",
    "Autumn brought cold wind and steady rain.",
    "Thank you for your help and your patience.",
]

private func rms(_ samples: [Float]) -> Double {
    guard !samples.isEmpty else { return 0 }
    let sum = samples.reduce(0.0) { $0 + Double($1) * Double($1) }
    return (sum / Double(samples.count)).squareRoot()
}

private func residentBytes() -> UInt64 {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
        }
    }
    return result == KERN_SUCCESS ? info.resident_size : 0
}

private func footprintBytes() -> UInt64 {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let result = withUnsafeMutablePointer(to: &info) { pointer in
        pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return result == KERN_SUCCESS ? info.phys_footprint : 0
}

private func writeWave(_ samples: [Float], to url: URL) throws {
    let sampleRate: UInt32 = 24_000
    let dataBytes = UInt32(samples.count * 2)
    var data = Data()
    func append<T>(_ value: T) {
        withUnsafeBytes(of: value) { data.append(contentsOf: $0) }
    }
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
        let clamped = max(-1, min(1, sample))
        append(Int16(clamped * Float(Int16.max)))
    }
    try data.write(to: url)
}

@Suite("Piper engine", .serialized)
struct PiperEngineTests {
    private func makeEngine() throws -> PiperEngine {
        let ukrainian = try #require(PiperFixture.ukrainian)
        let english = try #require(PiperFixture.english)
        return PiperEngine(modelDirectory: ukrainian, englishModelDirectory: english)
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func voicesExposeThreeUkrainianSpeakersAndOneEnglishVoice() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        defer { engine.unload() }

        let voices = engine.voices()
        #expect(voices.filter { $0.language == "uk" }.count == 3)
        #expect(voices.filter { $0.language == "en" }.count == 1)
        #expect(Set(voices.map(\.id)).isSuperset(of: ["uk-lada", "uk-mykyta", "uk-tetiana", "en-lessac"]))
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func allThreeUkrainianSpeakersProduceAudio() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        defer { engine.unload() }

        for voice in ["uk-lada", "uk-mykyta", "uk-tetiana"] {
            let audio = try await engine.synthesize("Сьогодні гарна погода, і небо ясне.", voice: voice, rate: 1)
            #expect(!audio.isEmpty, "\(voice) produced no audio")
            #expect(Double(audio.count) / TTSAudioFormat.sampleRate > 0.4, "\(voice) was too short")
            #expect(rms(audio) > 0.001, "\(voice) was silent")
        }
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func englishModelWorksAlone() async throws {
        let english = try #require(PiperFixture.english)
        let engine = PiperEngine(modelDirectory: english)
        try await engine.load { _ in }
        defer { engine.unload() }
        let audio = try await engine.synthesize("The morning light came slowly over the hills.", voice: "en-lessac", rate: 1)
        print("PIPER_EN_ONLY count=\(audio.count)")
        #expect(!audio.isEmpty)
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func producesAudibleAudioForTenUkrainianAndTenEnglishSentences() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        defer { engine.unload() }

        let outputFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("piper-evidence-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
        print("PIPER_EVIDENCE=\(outputFolder.path)")

        for (language, sentences, voice) in [
            ("uk", ukrainianSentences, "uk-lada"),
            ("en", englishSentences, "en-lessac"),
        ] {
            for (index, sentence) in sentences.enumerated() {
                let audio = try await engine.synthesize(sentence, voice: voice, rate: 1)
                let duration = Double(audio.count) / TTSAudioFormat.sampleRate
                #expect(!audio.isEmpty, "\(language) sentence \(index) produced no audio")
                #expect(duration > 0.4 && duration < 20, "\(language) sentence \(index) lasted \(duration)s")
                #expect(rms(audio) > 0.001, "\(language) sentence \(index) is silent")
                try writeWave(audio, to: outputFolder.appendingPathComponent("\(language)-\(index).wav"))
            }
        }
        #expect(engine.synthesisCount == 20)
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func rateExtremesScaleDurationAndKeepTheSameVoice() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        defer { engine.unload() }
        let output = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("t037-rate", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for (voice, sentence, tag) in [
            ("en-lessac", englishSentences[0], "en"),
            ("uk-lada", ukrainianSentences[0], "uk"),
        ] {
            let half = try await engine.synthesize(sentence, voice: voice, rate: 0.5)
            let normal = try await engine.synthesize(sentence, voice: voice, rate: 1)
            let double = try await engine.synthesize(sentence, voice: voice, rate: 2)
            #expect(!half.isEmpty && !normal.isEmpty && !double.isEmpty)
            #expect(rms(half) > 0.001 && rms(normal) > 0.001 && rms(double) > 0.001)
            let halfRatio = Double(half.count) / Double(normal.count)
            let doubleRatio = Double(double.count) / Double(normal.count)
            print(
                "T037_PIPER \(tag) voice=\(voice) "
                    + "normal=\(String(format: "%.3f", Double(normal.count) / TTSAudioFormat.sampleRate))s "
                    + "half=\(String(format: "%.3f", Double(half.count) / TTSAudioFormat.sampleRate))s "
                    + "double=\(String(format: "%.3f", Double(double.count) / TTSAudioFormat.sampleRate))s "
                    + "half_ratio=\(String(format: "%.3f", halfRatio)) "
                    + "double_ratio=\(String(format: "%.3f", doubleRatio))"
            )
            // Piper keeps a roughly fixed lead/trail silence, so whole-file
            // duration is monotonic but not exactly 2× / 0.5×.
            #expect(halfRatio > 1.4, "0.5× must be clearly slower")
            #expect(doubleRatio < 0.75, "2× must be clearly faster")
            #expect(half.count > normal.count && normal.count > double.count)
            try writeWave(half, to: output.appendingPathComponent("\(tag)-0.5.wav"))
            try writeWave(normal, to: output.appendingPathComponent("\(tag)-1.0.wav"))
            try writeWave(double, to: output.appendingPathComponent("\(tag)-2.0.wav"))
        }
        print("T037_RATE_DIR=\(output.path)")
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func repeatedSentenceComesFromCacheInsteadOfTheEngine() async throws {
        let engine = try makeEngine()
        try await engine.load { _ in }
        defer { engine.unload() }

        let sentence = "Сьогодні гарна погода, і небо ясне."
        let first = try await engine.synthesize(sentence, voice: "uk-lada", rate: 1)
        let second = try await engine.synthesize(sentence, voice: "uk-lada", rate: 1)

        #expect(!first.isEmpty)
        #expect(first == second)
        #expect(engine.synthesisCount == 1)
        #expect(engine.cachedHitCount == 1)
    }

    @Test(.enabled(if: PiperFixture.isAvailable))
    func unloadReleasesTheModelAndMemory() async throws {
        let engine = try makeEngine()
        let baseline = residentBytes()
        let baselineFootprint = footprintBytes()
        try await engine.load { _ in }
        _ = try await engine.synthesize("Сьогодні гарна погода.", voice: "uk-lada", rate: 1)
        let loaded = residentBytes()
        let loadedFootprint = footprintBytes()

        engine.unload()
        malloc_zone_pressure_relief(nil, 0)
        let released = residentBytes()
        let releasedFootprint = footprintBytes()

        print("PIPER_MEMORY baseline=\(baseline) loaded=\(loaded) released=\(released)")
        print("PIPER_FOOTPRINT baseline=\(baselineFootprint) loaded=\(loadedFootprint) released=\(releasedFootprint)")
        #expect(!engine.isLoaded)
        #expect(engine.voices().isEmpty)
        await #expect(throws: TTSEngineError.notLoaded) {
            _ = try await engine.synthesize("Сьогодні гарна погода.", voice: "uk-lada", rate: 1)
        }
        #expect(released < loaded, "unload kept \(released - loaded) bytes resident")
        #expect(releasedFootprint < loadedFootprint, "unload kept \(releasedFootprint - loadedFootprint) bytes of footprint")
    }

    /// T047 gate: an exported fine-tune must load through the stock VITS path,
    /// narrate Ukrainian, and stay faster than realtime on the phone.
    @Test(.enabled(if: PiperFixture.custom != nil))
    func fineTunedVoiceLoadsAndNarratesFasterThanRealtime() async throws {
        let directory = try #require(PiperFixture.custom)
        print("T047_MODEL_DIR=\(directory.path)")
        let onnx = try #require(
            (try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey]))
                .first { $0.pathExtension == "onnx" }
        )
        let fileSize = (try? onnx.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

        let engine = PiperEngine(modelDirectory: directory)
        let baselineFootprint = footprintBytes()
        let loadStart = CFAbsoluteTimeGetCurrent()
        try await engine.load { _ in }
        let loadSeconds = CFAbsoluteTimeGetCurrent() - loadStart
        defer { engine.unload() }
        let loadedFootprint = footprintBytes()
        let voice = try #require(engine.voices().first)

        let outputFolder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("t047", isDirectory: true)
        try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)

        var audioSeconds = 0.0
        var wallSeconds = 0.0
        var worstRTF = 0.0
        for (index, sentence) in ukrainianSentences.enumerated() {
            let start = CFAbsoluteTimeGetCurrent()
            let audio = try await engine.synthesize(sentence, voice: voice.id, rate: 1)
            let wall = CFAbsoluteTimeGetCurrent() - start
            let duration = Double(audio.count) / TTSAudioFormat.sampleRate
            #expect(!audio.isEmpty, "sentence \(index) produced no audio")
            #expect(rms(audio) > 0.001, "sentence \(index) is silent")
            let rtf = wall / duration
            worstRTF = max(worstRTF, rtf)
            wallSeconds += wall
            audioSeconds += duration
            print("T047_RTF \(index) wall=\(String(format: "%.3f", wall))s audio=\(String(format: "%.3f", duration))s rtf=\(String(format: "%.3f", rtf))")
            try writeWave(audio, to: outputFolder.appendingPathComponent("uk-\(index).wav"))
        }

        let meanRTF = wallSeconds / audioSeconds
        print("T047_GATE voice=\(voice.id) onnx_bytes=\(fileSize) load_s=\(String(format: "%.3f", loadSeconds)) baseline_footprint=\(baselineFootprint) loaded_footprint=\(loadedFootprint) mean_rtf=\(String(format: "%.3f", meanRTF)) max_rtf=\(String(format: "%.3f", worstRTF))")
        #expect(worstRTF < 1.0, "slowest sentence ran at RTF \(worstRTF)")
        #expect(fileSize <= 100_000_000, "ONNX is \(fileSize) bytes, over the 100 MB gate")
    }
}
