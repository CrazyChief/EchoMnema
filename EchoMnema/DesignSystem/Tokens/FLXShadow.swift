import SwiftUI

public enum FLXShadow {
    static let softRadius: CGFloat = 10;  static let softOpacity: Double = 0.18   // y 2
    static let glowRadius: CGFloat = 18;  static let glowOpacity: Double = 0.32   // y 8
    static let strongRadius: CGFloat = 26; static let strongOpacity: Double = 0.45 // y 8
}
public enum FLXShadowLevel { case none, soft, glow, glowStrong }

/// Emerald glow is the app's only elevation. Apply it to a view that already has
/// an opaque fill and a clip shape, otherwise SwiftUI traces the glyphs.
public struct FLXShadowModifier: ViewModifier {
    public var level: FLXShadowLevel

    @Environment(\.flxTheme) private var theme

    public init(level: FLXShadowLevel) {
        self.level = level
    }

    public func body(content: Content) -> some View {
        content.shadow(color: theme.colors.primary.opacity(opacity), radius: radius, x: 0, y: y)
    }

    private var radius: CGFloat {
        switch level {
        case .none: 0
        case .soft: FLXShadow.softRadius
        case .glow: FLXShadow.glowRadius
        case .glowStrong: FLXShadow.strongRadius
        }
    }

    private var opacity: Double {
        switch level {
        case .none: 0
        case .soft: FLXShadow.softOpacity
        case .glow: FLXShadow.glowOpacity
        case .glowStrong: FLXShadow.strongOpacity
        }
    }

    private var y: CGFloat {
        switch level {
        case .none: 0
        case .soft: 2
        case .glow, .glowStrong: 8
        }
    }
}

extension View {
    public func flxShadow(_ level: FLXShadowLevel) -> some View {
        modifier(FLXShadowModifier(level: level))
    }
}

private struct FLXShadowPreviewCard: View {
    let level: FLXShadowLevel
    let title: String

    @Environment(\.flxTheme) private var theme

    var body: some View {
        Text(title)
            .flxFont(.headline)
            .foregroundStyle(theme.colors.primaryForeground)
            .frame(width: 160, height: 56)
            .background(theme.colors.primary)
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.md))
            .flxShadow(level)
    }
}

#Preview("FLXShadow levels") {
    VStack(spacing: FLXSpacing.xl) {
        FLXShadowPreviewCard(level: .none, title: "none")
        FLXShadowPreviewCard(level: .soft, title: "soft")
        FLXShadowPreviewCard(level: .glow, title: "glow")
        FLXShadowPreviewCard(level: .glowStrong, title: "glowStrong")
    }
    .padding(FLXSpacing.xxxl)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(FLXTheme.ember.colors.background)
    .flxTheme(.ember)
}
