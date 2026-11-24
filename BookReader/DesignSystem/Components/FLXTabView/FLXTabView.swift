import SwiftUI

/// Root navigation. FlexNative ships Tab View as native SwiftUI rather than a
/// registry file, so this keeps the design-system name over the native control.
public struct FLXTabView<Content: View>: View {
    private let content: Content
    private let selection: Binding<Int>?

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = nil
    }

    /// Screenshot and UI-test hook: a bound selection still renders the native
    /// tab bar, so the captured screen keeps the real root chrome.
    public init(selection: Binding<Int>, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.selection = selection
    }

    public var body: some View {
        if let selection {
            TabView(selection: selection) { content }
        } else {
            TabView { content }
        }
    }
}
