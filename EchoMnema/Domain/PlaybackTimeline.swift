import Foundation

/// Maps a queued window of sentence durations to a sentence and the offset
/// inside it. Pure: boundaries come from buffer durations, not a hardware
/// clock, so gapless playback and seeks stay deterministic.
struct PlaybackTimeline {
    struct Entry: Equatable {
        let sentence: SentenceID
        let duration: TimeInterval
    }

    struct Cursor: Equatable {
        let sentence: SentenceID
        let offset: TimeInterval
    }

    private(set) var entries: [Entry]
    private let starts: [TimeInterval]
    private let totalDuration: TimeInterval
    private var lastEventIndex: Int?

    init(entries: [Entry]) {
        self.entries = entries.filter { $0.duration > 0 }
        var starts: [TimeInterval] = []
        var running: TimeInterval = 0
        for entry in self.entries {
            starts.append(running)
            running += entry.duration
        }
        self.starts = starts
        self.totalDuration = running
    }

    var duration: TimeInterval { totalDuration }

    /// Binary search: current time → `SentenceID` + offset within that sentence.
    func cursor(at time: TimeInterval) -> Cursor? {
        guard let index = index(at: time) else { return nil }
        return Cursor(sentence: entries[index].sentence, offset: time - starts[index])
    }

    /// Emits every newly reached sentence exactly once. Any step size produces
    /// the same ordered boundary list.
    mutating func advance(to time: TimeInterval) -> [SentenceID] {
        guard let index = index(at: time) else { return [] }
        let first = (lastEventIndex ?? -1) + 1
        lastEventIndex = index
        guard first <= index else { return [] }
        return entries[first...index].map(\.sentence)
    }

    /// A seek is one event at its target; it never replays the path behind it.
    mutating func seek(to time: TimeInterval) -> SentenceID? {
        guard let index = index(at: time) else {
            lastEventIndex = nil
            return nil
        }
        lastEventIndex = index
        return entries[index].sentence
    }

    private func index(at time: TimeInterval) -> Int? {
        guard !entries.isEmpty, time >= 0, time < totalDuration else { return nil }

        var low = 0
        var high = starts.count - 1
        var result = 0
        while low <= high {
            let mid = (low + high) / 2
            if starts[mid] <= time {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return result
    }
}
