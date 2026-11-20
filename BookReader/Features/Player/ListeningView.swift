import SwiftUI

/// Placeholder for T036. The push target proves this tab owns its own back stack.
struct ListeningView: View {
    @Environment(\.flxTheme) private var theme

    var body: some View {
        VStack(spacing: FLXSpacing.xl) {
            FLXEmpty {
                FLXEmptyHeader {
                    FLXEmptyMedia(variant: .icon) {
                        Image(systemName: "headphones")
                    }
                    FLXEmptyTitle("Nothing playing")
                    FLXEmptyDescription("Narration appears here once you start listening to a book.")
                }
            }

            NavigationLink("Preview listening detail") {
                Text("Listening detail")
                    .flxFont(.body)
                    .foregroundStyle(theme.colors.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.colors.background.ignoresSafeArea())
                    .navigationTitle("Listening detail")
            }
            .flxFont(.body)
        }
        .padding(FLXSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Listening")
    }
}
