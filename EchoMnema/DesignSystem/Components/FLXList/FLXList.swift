import SwiftUI

/// FlexNative ships List as native SwiftUI guidance rather than a registry
/// file, so this keeps the design-system name and the canvas behind the rows.
public struct FLXList<Content: View>: View {
    @Environment(\.flxTheme) private var theme

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        List {
            content
        }
        .flxItemTitleStyle(FLXWrappingItemTitleStyle())
        .scrollContentBackground(.hidden)
        .background(theme.colors.background)
    }
}
