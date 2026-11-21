import SwiftUI
import SwiftData
import UIKit

@main
struct BookReaderApp: App {
    private let container: ModelContainer
    @StateObject private var nowPlaying = NowPlayingController()

    init() {
        do {
            container = try ModelContainer.app()
        } catch {
            fatalError("SwiftData container unavailable: \(error)")
        }
        Self.applyEmberChrome()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .flxTheme(.ember) // themed once, at the root
                .environmentObject(nowPlaying)
        }
        .modelContainer(container)
    }

    /// Navigation chrome is drawn by UIKit, so it cannot read the SwiftUI
    /// environment. Tokens are applied once here, from the same Ember preset.
    private static func applyEmberChrome() {
        let theme = FLXTheme.ember
        let canvas = UIColor(theme.colors.background)
        let muted = UIColor(theme.colors.mutedForeground)
        let tint = UIColor(theme.colors.tint)

        // System-drawn surfaces (alerts, pickers) do not inherit the asset accent
        // on their own; AccentColor is the only handle the theme has on them.
        UIView.appearance().tintColor = UIColor(named: "AccentColor")

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = canvas
        tab.shadowColor = canvas // same value as canvas: no hairline separator
        tab.stackedLayoutAppearance.normal.iconColor = muted
        tab.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: muted]
        tab.stackedLayoutAppearance.selected.iconColor = tint
        tab.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: tint]
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = canvas
        nav.shadowColor = canvas
        nav.titleTextAttributes = [.foregroundColor: UIColor(theme.colors.foreground)]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor(theme.colors.foreground)]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
    }
}
