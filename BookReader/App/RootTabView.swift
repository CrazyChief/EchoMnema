import SwiftUI

/// Root shell. Three independent stacks over one shared mini-player inset.
/// The Ember theme is applied once above this view, in `BookReaderApp`.
struct RootTabView: View {
    @Environment(\.flxTheme) private var theme

    var body: some View {
        FLXTabView {
            NavigationStack { LibraryView() }
                .tabItem { Label("Library", systemImage: "books.vertical") }

            NavigationStack { ListeningView() }
                .tabItem { Label("Listening", systemImage: "headphones") }

            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .safeAreaInset(edge: .bottom, spacing: FLXSpacing.none) {
            MiniPlayerSlot()
        }
        .background(theme.colors.background)
    }
}

/// Docked above the tab bar on every tab. Playback state lands in T036; until a
/// session exists the slot occupies no space, per "mini player when a session exists".
private struct MiniPlayerSlot: View {
    var body: some View {
        // T036 renders the now-playing bar here. One inset for all tabs means a
        // session is never re-parented (and never restarted) when tabs change.
        EmptyView()
    }
}
