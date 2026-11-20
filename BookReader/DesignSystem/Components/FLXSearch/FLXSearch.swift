import SwiftUI

/// Native search field with the theme tint, so the cancel button is emerald.
public struct FLXSearch: ViewModifier {
    @Environment(\.flxTheme) private var theme

    @Binding private var text: String
    private let prompt: Text?

    public init(text: Binding<String>, prompt: LocalizedStringKey = "Search") {
        self._text = text
        self.prompt = Text(prompt)
    }

    public func body(content: Content) -> some View {
        content
            .searchable(text: $text, prompt: prompt)
            .tint(theme.colors.primary)
    }
}

extension View {
    public func flxSearch(text: Binding<String>, prompt: LocalizedStringKey = "Search") -> some View {
        modifier(FLXSearch(text: text, prompt: prompt))
    }
}
