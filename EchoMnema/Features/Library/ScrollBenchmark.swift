#if DEBUG
import UIKit

/// DEBUG-only frame meter for the scroll and typing checks. The scroll pass is
/// started by `BOOKREADER_SCROLL_BENCH=1`; the search pass by
/// `BOOKREADER_SEARCH_BENCH=<query>`.
@MainActor
final class ScrollBenchmark {
    private let tag: String
    private var link: CADisplayLink?
    private var firstTimestamp: CFTimeInterval = 0
    private var lastTimestamp: CFTimeInterval = 0
    private var frames = 0
    private var hitches = 0
    private var maxInterval: CFTimeInterval = 0

    init(tag: String = "T017BENCH") {
        self.tag = tag
    }

    func start() {
        print("[\(tag)] started")
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        if lastTimestamp > 0 {
            let interval = link.timestamp - lastTimestamp
            maxInterval = max(maxInterval, interval)
            if interval > 1.0 / 50.0 { hitches += 1 }
        } else {
            firstTimestamp = link.timestamp
        }
        lastTimestamp = link.timestamp
        frames += 1
    }

    @discardableResult
    func finish() -> String {
        guard let link else { return "" }
        link.invalidate()
        self.link = nil

        // `link.timestamp` is the time of the last displayed frame; using it
        // avoids counting the idle gap after scrolling stopped.
        let elapsed = max(lastTimestamp - firstTimestamp, 0.001)
        let fps = Double(frames - 1) / elapsed
        let summary = "[\(tag)] frames=\(frames) seconds=\(String(format: "%.2f", elapsed)) "
            + "avgFPS=\(String(format: "%.1f", fps)) "
            + "hitchesOver20ms=\(hitches) "
            + "maxFrameMs=\(String(format: "%.1f", maxInterval * 1_000))"
        print(summary)
        return summary
    }
}
#endif
