import SwiftUI

/// Settings root. Reading, narration, translation and storage sections are
/// built by later tasks; the model manager is reachable from here now.
struct SettingsView: View {
    @Environment(\.flxTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.lg) {
                Text("On-device")
                    .flxFont(.headline)
                    .foregroundStyle(theme.colors.mutedForeground)
                FLXItemGroup {
                    NavigationLink {
                        ModelManagerView()
                    } label: {
                        FLXItem(variant: .muted) {
                            FLXItemContent {
                                FLXItemTitle("Models & storage")
                                FLXItemDescription("Download, verify, activate and delete narration and translation models.")
                            }
                            FLXItemActions {
                                Image(systemName: "chevron.right")
                                    .flxFont(.body)
                                    .foregroundStyle(theme.colors.mutedForeground)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(FLXSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Settings")
    }
}
