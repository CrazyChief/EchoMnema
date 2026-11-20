import SwiftUI

/// Root navigation. FlexNative ships Tab View as native SwiftUI rather than a
/// registry file, so this keeps the design-system name over the native control.
public struct FLXTabView<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        TabView {
            content
        }
    }
}
