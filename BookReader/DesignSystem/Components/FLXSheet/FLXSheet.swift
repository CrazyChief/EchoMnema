import SwiftUI

/// Native sheet with FLX corners and a solid background when Reduce
/// Transparency is on, because the system material would show through.
public struct FLXSheet<SheetContent: View>: ViewModifier {
    @Environment(\.flxTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Binding private var isPresented: Bool
    private let detents: Set<PresentationDetent>
    private let content: () -> SheetContent

    public init(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = [.large],
        @ViewBuilder content: @escaping () -> SheetContent
    ) {
        self._isPresented = isPresented
        self.detents = detents
        self.content = content
    }

    public func body(content base: Content) -> some View {
        base.sheet(isPresented: $isPresented) {
            let sheet = content()
                .presentationDetents(detents)
                .presentationCornerRadius(theme.radius.xxl)
            if reduceTransparency {
                sheet.presentationBackground(theme.colors.background)
            } else {
                sheet
            }
        }
    }
}

extension View {
    public func flxSheet<Content: View>(
        isPresented: Binding<Bool>,
        detents: Set<PresentationDetent> = [.large],
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(FLXSheet(isPresented: isPresented, detents: detents, content: content))
    }

    /// Item-based presentation: the sheet is built from the value that opened
    /// it, so a boolean and its payload cannot race.
    public func flxSheet<Item: Identifiable, Content: View>(
        item: Binding<Item?>,
        detents: Set<PresentationDetent> = [.large],
        @ViewBuilder content: @escaping (Item) -> Content
    ) -> some View {
        modifier(FLXItemSheet(item: item, detents: detents, content: content))
    }
}

private struct FLXItemSheet<Item: Identifiable, SheetContent: View>: ViewModifier {
    @Environment(\.flxTheme) private var theme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Binding var item: Item?
    let detents: Set<PresentationDetent>
    let content: (Item) -> SheetContent

    func body(content base: Content) -> some View {
        base.sheet(item: $item) { value in
            let sheet = content(value)
                .presentationDetents(detents)
                .presentationCornerRadius(theme.radius.xxl)
            if reduceTransparency {
                sheet.presentationBackground(theme.colors.background)
            } else {
                sheet
            }
        }
    }
}
