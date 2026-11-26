import SwiftUI

/// Chapter titles wrap; FlexNative's default clips at one line, and a long
/// Ukrainian title must not be silently cut (03-design-spec.md §4).
public struct FLXWrappingItemTitleStyle: FLXItemTitleStyle {
    @Environment(\.flxTheme) private var theme

    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.title
            .flxFont(.callout, weight: .medium)
            .foregroundStyle(theme.colors.foreground)
    }
}
