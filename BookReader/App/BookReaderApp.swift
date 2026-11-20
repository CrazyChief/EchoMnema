import SwiftUI
import SwiftData
import UIKit

@main
struct BookReaderApp: App {
    init() {
        // System-drawn surfaces (alerts, pickers) do not inherit the asset accent
        // on their own; AccentColor is the only handle the theme has on them.
        UIView.appearance().tintColor = UIColor(named: "AccentColor")
    }

    var body: some Scene {
        WindowGroup {
            RootPlaceholder()
                .flxTheme(.ember)
        }
    }
}

private struct RootPlaceholder: View {
    @Environment(\.flxTheme) private var theme

    var body: some View {
        Text("BookReader")
            .foregroundStyle(theme.colors.foreground)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.background.ignoresSafeArea())
    }
}
