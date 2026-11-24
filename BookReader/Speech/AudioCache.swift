import CryptoKit
import Foundation

/// Synthesised sentences on disk as WAV, keyed by content + voice + engine +
/// rate and capped by LRU. A cache miss is the only path back to the engine.
actor AudioCache {
    nonisolated static let defaultLimitBytes: Int64 = 500 * 1_024 * 1_024

    private struct Entry {
        let size: Int64
        var lastAccess: Date
        var sequence: UInt64
    }

    let root: URL
    let limitBytes: Int64
    private var entries: [URL: Entry] = [:]
    private var nextSequence: UInt64 = 0

    init(root: URL = AudioCache.defaultRoot, limitBytes: Int64 = AudioCache.defaultLimitBytes) {
        self.root = root
        self.limitBytes = limitBytes
        entries = Self.scan(root)
        nextSequence = UInt64(entries.count)
    }

    nonisolated static var defaultRoot: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("Audio", isDirectory: true)
    }

    /// `sha256(text + voiceID + engineID + rate)`; the separators keep the
    /// fields from colliding when concatenated.
    nonisolated static func key(text: String, voiceID: String, engineID: String, rate: Float) -> String {
        let material = "\(text)|\(voiceID)|\(engineID)|\(rate)"
        return SHA256.hash(data: Data(material.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    var totalBytes: Int64 {
        entries.values.reduce(0) { $0 + $1.size }
    }

    func audio(bookID: UUID, key: String) -> [Float]? {
        let url = fileURL(bookID: bookID, key: key)
        guard let samples = Self.readWAV(at: url) else {
            entries[url] = nil
            return nil
        }
        touch(url)
        return samples
    }

    func store(_ samples: [Float], bookID: UUID, key: String) {        let url = fileURL(bookID: bookID, key: key)
        guard let data = Self.wavData(samples) else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
        } catch {
            return
        }
        nextSequence += 1
        entries[url] = Entry(size: Int64(data.count), lastAccess: Date(), sequence: nextSequence)
        evictIfNeeded()
    }

    /// Removes every cached WAV. In-flight buffers already handed to the audio
    /// graph stay in memory; the next cache miss re-synthesises.
    func purgeAll() {
        try? FileManager.default.removeItem(at: root)
        entries.removeAll()
    }

    func fileURL(bookID: UUID, key: String) -> URL {
        root.appendingPathComponent(bookID.uuidString, isDirectory: true)
            .appendingPathComponent("\(key).wav", isDirectory: false)
    }

    private func touch(_ url: URL) {
        guard var entry = entries[url] else { return }
        nextSequence += 1
        entry.lastAccess = Date()
        entry.sequence = nextSequence
        entries[url] = entry
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
    }

    private func evictIfNeeded() {
        var total = totalBytes
        while total > limitBytes,
              let oldest = entries.min(by: {
                  ($0.value.lastAccess, $0.value.sequence) < ($1.value.lastAccess, $1.value.sequence)
              }) {
            try? FileManager.default.removeItem(at: oldest.key)
            total -= oldest.value.size
            entries[oldest.key] = nil
        }
    }

    private static func scan(_ root: URL) -> [URL: Entry] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        guard let files = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys
        ) else { return [:] }

        var result: [URL: Entry] = [:]
        for case let url as URL in files where url.pathExtension.lowercased() == "wav" {
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  let size = values.fileSize else { continue }
            result[url] = Entry(
                size: Int64(size),
                lastAccess: values.contentModificationDate ?? .distantPast,
                sequence: 0
            )
        }
        return result
    }

    // MARK: - WAV (24 kHz mono 16-bit PCM)

    private static func wavData(_ samples: [Float]) -> Data? {
        guard samples.count <= (Int(UInt32.max) - 44) / 2 else { return nil }
        let byteCount = UInt32(samples.count * 2)
        var data = Data(capacity: 44 + Int(byteCount))

        data.append(contentsOf: "RIFF".utf8)
        append(UInt32(36) + byteCount, to: &data)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        append(UInt32(16), to: &data)
        append(UInt16(1), to: &data) // PCM
        append(UInt16(1), to: &data) // mono
        append(UInt32(TTSAudioFormat.sampleRate), to: &data)
        append(UInt32(TTSAudioFormat.sampleRate) * 2, to: &data) // byte rate
        append(UInt16(2), to: &data) // block align
        append(UInt16(16), to: &data) // bits per sample
        data.append(contentsOf: "data".utf8)
        append(byteCount, to: &data)

        for sample in samples {
            let clamped = Int16((min(max(sample, -1), 1) * Float(Int16.max)).rounded())
            append(UInt16(bitPattern: clamped), to: &data)
        }
        return data
    }

    private static func readWAV(at url: URL) -> [Float]? {
        guard let data = try? Data(contentsOf: url), data.count >= 44 else { return nil }

        func u16(_ offset: Int) -> UInt16 {
            UInt16(data[offset]) | UInt16(data[offset + 1]) << 8
        }
        func u32(_ offset: Int) -> UInt32 {
            UInt32(data[offset]) | UInt32(data[offset + 1]) << 8
                | UInt32(data[offset + 2]) << 16 | UInt32(data[offset + 3]) << 24
        }

        guard data[0..<4].elementsEqual("RIFF".utf8),
              data[8..<12].elementsEqual("WAVE".utf8),
              u16(20) == 1, u16(22) == 1,
              u32(24) == UInt32(TTSAudioFormat.sampleRate),
              u16(34) == 16 else { return nil }

        let count = Int(min(u32(40), UInt32(data.count - 44))) / 2
        var samples = [Float]()
        samples.reserveCapacity(count)
        for index in 0..<count {
            let offset = 44 + index * 2
            let bits = UInt16(data[offset]) | UInt16(data[offset + 1]) << 8
            samples.append(Float(Int16(bitPattern: bits)) / 32_768)
        }
        return samples
    }

    private static func append<T: FixedWidthInteger>(_ value: T, to data: inout Data) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
}
