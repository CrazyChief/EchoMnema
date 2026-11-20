import SwiftUI

/// Placeholder for the settings screens. The push target proves this tab owns
/// its own back stack.
struct SettingsView: View {
    @Environment(\.flxTheme) private var theme

    var body: some View {
        VStack(spacing: FLXSpacing.xl) {
            FLXEmpty {
                FLXEmptyHeader {
                    FLXEmptyMedia(variant: .icon) {
                        Image(systemName: "gearshape")
                    }
                    FLXEmptyTitle("No settings yet")
                    FLXEmptyDescription("Reading, narration, translation and storage controls arrive in later tasks.")
                }
            }

            NavigationLink("Preview settings detail") {
                Text("Settings detail")
                    .flxFont(.body)
                    .foregroundStyle(theme.colors.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.colors.background.ignoresSafeArea())
                    .navigationTitle("Settings detail")
            }
            .flxFont(.body)
        }
        .padding(FLXSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Settings")
    }
}
