import SwiftUI

/// Native segmented picker; the title stays available to VoiceOver.
public struct FLXSegmentedControl<SelectionValue: Hashable, Content: View>: View {
    @Binding private var selection: SelectionValue
    private let label: LocalizedStringKey
    private let content: () -> Content

    public init(
        _ label: LocalizedStringKey,
        selection: Binding<SelectionValue>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self._selection = selection
        self.label = label
        self.content = content
    }

    public var body: some View {
        Picker(label, selection: $selection, content: content)
            .pickerStyle(.segmented)
            .labelsHidden()
    }
}
