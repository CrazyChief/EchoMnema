import SwiftUI

/// Places sentence views one after another and wraps the line when the next
/// sentence no longer fits. A single `Text` cannot own per-sentence backgrounds
/// or taps, so each sentence stays its own subview.
struct SentenceFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 0

    // MARK: Pure placement (unit-tested)

    static func frames(
        for sizes: [CGSize],
        in width: CGFloat,
        horizontalSpacing: CGFloat = 0
    ) -> [CGRect] {
        guard width > 0 else { return [] }

        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for size in sizes {
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + horizontalSpacing
        }
        return frames
    }

    /// The child under a point, or `nil` in the gap between rows.
    static func index(at point: CGPoint, in frames: [CGRect]) -> Int? {
        frames.firstIndex { $0.contains(point) }
    }

    // MARK: Layout

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let width = proposal.width ?? .infinity
        let sizes = measure(subviews, width: width)
        let frames = Self.frames(
            for: sizes,
            in: width.isFinite ? width : .greatestFiniteMagnitude,
            horizontalSpacing: horizontalSpacing
        )
        return CGSize(
            width: width.isFinite ? width : (frames.map(\.maxX).max() ?? 0),
            height: frames.map(\.maxY).max() ?? 0
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let sizes = measure(subviews, width: bounds.width)
        let frames = Self.frames(
            for: sizes,
            in: bounds.width,
            horizontalSpacing: horizontalSpacing
        )

        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    private func measure(_ subviews: Subviews, width: CGFloat) -> [CGSize] {
        let proposal = ProposedViewSize(width: width.isFinite ? width : nil, height: nil)
        return subviews.map { $0.sizeThatFits(proposal) }
    }
}
