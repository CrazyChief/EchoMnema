import SwiftUI

/// Faces the reader may choose. Both are system designs — no font dependency.
public enum FLXReadingFont: String, CaseIterable, Identifiable, Sendable {
    case serif
    case sans

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .serif: "Serif"
        case .sans: "Sans"
        }
    }
}

/// The one namespace allowed to set reading type outside the system text scale.
public enum FLXReading {
    public static let minSize: CGFloat = 16
    public static let maxSize: CGFloat = 26
    public static let defaultSize: CGFloat = 19

    public static let minLineHeight: CGFloat = 1.3
    public static let maxLineHeight: CGFloat = 1.9
    /// The documented default; a book may store any value between min and max.
    public static let lineHeightFactor: CGFloat = 1.55

    public static let paragraphSpacing: CGFloat = 16
    public static let maxMeasure: CGFloat = 640
    /// Width of the active-sentence marker.
    public static let markerWidth: CGFloat = 3

    /// Global defaults. A book without its own typography inherits these.
    public enum Defaults {
        public static let sizeKey = "reading.default.size"
        public static let lineHeightKey = "reading.default.lineHeight"
        public static let fontKey = "reading.default.font"
    }

    public static func lineSpacing(for size: CGFloat, lineHeight: CGFloat = lineHeightFactor) -> CGFloat {
        size * (max(lineHeight, 1) - 1)
    }

    /// The only font construction for book body text.
    public static func font(for family: FLXReadingFont, size: CGFloat) -> Font {
        switch family {
        case .serif: .system(size: size, design: .serif)
        case .sans: .system(size: size, design: .default)
        }
    }
}

extension View {
    /// Reader body copy at a book-chosen size, face and line height. Chrome never uses this.
    public func flxReading(
        size: CGFloat,
        family: FLXReadingFont = .serif,
        lineHeight: CGFloat = FLXReading.lineHeightFactor
    ) -> some View {
        font(FLXReading.font(for: family, size: size))
            .lineSpacing(FLXReading.lineSpacing(for: size, lineHeight: lineHeight))
    }
}
