import AVFoundation
import Foundation
@testable import BookReader

/// Writes rendered samples as 16-bit PCM in the simulator's Documents folder
/// so the evidence run can copy and inspect the actual recording.
enum AudioEvidence {
    @discardableResult
    static func write(_ samples: ArraySlice<Float>, name: String) throws -> URL {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)

        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: TTSAudioFormat.sampleRate,
            channels: 1
        ) else { return url }

        let file = try AVAudioFile(
            forWriting: url,
            settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: TTSAudioFormat.sampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
            ]
        )

        let chunk = 24_000 * 10
        var offset = samples.startIndex
        while offset < samples.endIndex {
            let count = min(chunk, samples.endIndex - offset)
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: format,
                frameCapacity: AVAudioFrameCount(count)
            ), let channel = buffer.floatChannelData?[0] else { break }
            buffer.frameLength = AVAudioFrameCount(count)
            samples[offset..<(offset + count)].withContiguousStorageIfAvailable { source in
                guard let base = source.baseAddress else { return }
                channel.update(from: base, count: count)
            }
            try file.write(from: buffer)
            offset += count
        }
        return url
    }
}
