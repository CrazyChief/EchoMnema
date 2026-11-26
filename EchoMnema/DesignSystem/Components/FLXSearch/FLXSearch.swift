import SwiftUI

/// Native search field with the theme tint, so the cancel button is emerald.
public struct FLXSearch: ViewModifier {
    @Environment(\.flxTheme) private var theme

    @Binding private var text: String
    private let prompt: Text?
    private let placement: SearchFieldPlacement

    public init(
        text: Binding<String>,
        prompt: LocalizedStringKey = "Search",
        placement: SearchFieldPlacement = .automatic
    ) {
        self._text = text
        self.prompt = Text(prompt)
        self.placement = placement
    }

    public func body(content: Content) -> some View {
        content
            .searchable(text: $text, placement: placement, prompt: prompt)
            .tint(theme.colors.primary)
    }
}

extension View {
    public func flxSearch(
        text: Binding<String>,
        prompt: LocalizedStringKey = "Search",
        placement: SearchFieldPlacement = .automatic
    ) -> some View {
        modifier(FLXSearch(text: text, prompt: prompt, placement: placement))
    }
}
