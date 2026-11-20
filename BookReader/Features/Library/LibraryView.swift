import SwiftUI

/// Placeholder for T017. The push target proves this tab owns its own back stack.
struct LibraryView: View {
    @Environment(\.flxTheme) private var theme

    var body: some View {
        VStack(spacing: FLXSpacing.xl) {
            FLXEmpty {
                FLXEmptyHeader {
                    FLXEmptyMedia(variant: .icon) {
                        Image(systemName: "books.vertical")
                    }
                    FLXEmptyTitle("No books yet")
                    FLXEmptyDescription("Import an EPUB, TXT, FB2 or PDF to start listening.")
                }
            }

            NavigationLink("Preview library detail") {
                Text("Library detail")
                    .flxFont(.body)
                    .foregroundStyle(theme.colors.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.colors.background.ignoresSafeArea())
                    .navigationTitle("Library detail")
            }
            .flxFont(.body)
        }
        .padding(FLXSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Library")
    }
}
