import Foundation

/// Read-along follow state. Spoken sentences arrive on their own boundaries;
/// this only decides whether the reader keeps them on the 35 % line.
@Observable
final class HighlightController {
    private(set) var activeSentence: SentenceID?
    private(set) var isPlaying = false
    private(set) var followMode = true

    /// Follow is offered only while narration is running and the user has
    /// scrolled away from the spoken sentence.
    var showsFollowPill: Bool {
        activeSentence != nil && isPlaying && !followMode
    }

    func sentenceChanged(_ sentence: SentenceID?) {
        activeSentence = sentence
    }

    func playbackChanged(_ playing: Bool) {
        isPlaying = playing
    }

    func userDidDrag() {
        followMode = false
    }

    func resumeFollowing() {
        followMode = true
    }
}
