#if DEBUG
import UIKit

/// DEBUG-only frame meter for the physical-device scroll check. It is started by
/// `BOOKREADER_SCROLL_BENCH=1` and prints one line when the pass finishes.
@MainActor
final class ScrollBenchmark {
    private var link: CADisplayLink?
    private var firstTimestamp: CFTimeInterval = 0
    private var lastTimestamp: CFTimeInterval = 0
    private var frames = 0
    private var hitches = 0
    private var maxInterval: CFTimeInterval = 0

    func start() {
        print("[T017BENCH] started")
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

    func finish() {
        guard let link else { return }
        link.invalidate()
        self.link = nil

        // `link.timestamp` is the time of the last displayed frame; using it
        // avoids counting the idle gap after scrolling stopped.
        let elapsed = max(lastTimestamp - firstTimestamp, 0.001)
        let fps = Double(frames - 1) / elapsed
        print(
            "[T017BENCH] frames=\(frames) seconds=\(String(format: "%.2f", elapsed)) "
                + "avgFPS=\(String(format: "%.1f", fps)) "
                + "hitchesOver20ms=\(hitches) "
                + "maxFrameMs=\(String(format: "%.1f", maxInterval * 1_000))"
        )
    }
}
#endif
