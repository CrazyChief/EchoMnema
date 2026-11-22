import SwiftUI

/// The one prompt field a reader can edit: the style note sent with every
/// translation. Saving it invalidates translations built under the old note.
struct TranslationInstructionsSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let supportsPrompt: Bool
    let onSave: (String) -> Void

    @State private var prompt: String

    init(prompt: String, supportsPrompt: Bool, onSave: @escaping (String) -> Void) {
        _prompt = State(initialValue: prompt)
        self.supportsPrompt = supportsPrompt
        self.onSave = onSave
    }

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.lg) {
                    FLXTextField("For example: keep character names unchanged", text: $prompt)
                    Text(
                        supportsPrompt
                            ? "Sent with every sentence. Changing it rebuilds translations from your current sentence."
                            : "This engine does not accept extra instructions. Choose a Qwen3 model to use a style note."
                    )
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
                }
                .padding(FLXSpacing.xl)
            }
            footer
        }
        .background(theme.colors.background.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text("Translation instructions")
                .flxFont(.title2, weight: .semibold)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)
            Text("Only this book changes.")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FLXSpacing.xl)
    }

    private var footer: some View {
        FLXButton("Save", variant: .primary) {
            onSave(prompt)
            dismiss()
        }
        .disabled(!supportsPrompt)
        .padding(FLXSpacing.xl)
    }
}
