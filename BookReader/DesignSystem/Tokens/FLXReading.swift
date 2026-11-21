import SwiftUI

/// The one namespace allowed to set reading type outside the system text scale.
public enum FLXReading {
    public static let minSize: CGFloat = 16
    public static let maxSize: CGFloat = 26
    public static let defaultSize: CGFloat = 19
    public static let lineHeightFactor: CGFloat = 1.55
    public static let paragraphSpacing: CGFloat = 16
    public static let maxMeasure: CGFloat = 640
    /// Width of the active-sentence marker.
    public static let markerWidth: CGFloat = 3

    public static func lineSpacing(for size: CGFloat) -> CGFloat {
        size * (lineHeightFactor - 1)
    }
}

extension View {
    /// Serif body copy at a reader-chosen size. Chrome never uses this.
    public func flxReading(size: CGFloat) -> some View {
        font(.system(size: size, design: .serif))
            .lineSpacing(FLXReading.lineSpacing(for: size))
    }
}
