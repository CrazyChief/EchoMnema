import SwiftData
import SwiftUI
import UIKit

/// Root shell. Each tab owns its mini-player inset so the bar sits above the
/// tab bar instead of over its labels. The Ember theme is applied once above
/// this view, in `BookReaderApp`.
struct RootTabView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var nowPlaying: NowPlayingController

    @State private var showingNowPlaying = false
    @State private var selectedTab = 0
    @StateObject private var appleTranslation = AppleTranslationBridge()
    #if DEBUG
    @State private var showingTranslationDemo = false
    @State private var showingLlamaDemo = false
    #endif

    var body: some View {
        appleTranslation.host(tabBody)
            .onAppear {
                nowPlaying.setAppleTranslationEngine(appleTranslation.engine)
            }
    }

    private var tabBody: some View {
        FLXTabView(selection: $selectedTab) {
            NavigationStack {
                LibraryView()
                    .miniPlayerDock { showingNowPlaying = true }
            }
            .tabItem { Label("Library", systemImage: "books.vertical") }
            .tag(0)

            NavigationStack {
                ListeningView()
                    .miniPlayerDock { showingNowPlaying = true }
            }
            .tabItem { Label("Listening", systemImage: "headphones") }
            .tag(1)

            NavigationStack {
                SettingsView()
                    .miniPlayerDock { showingNowPlaying = true }
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
            .tag(2)
        }
        .background(theme.colors.background)
        .flxSheet(isPresented: $showingNowPlaying) {
            NowPlayingSheet(controller: nowPlaying)
                .onAppear(perform: nowPlaying.showMiniPlayer)
        }
        .flxToast(
            nowPlaying.toastMessage ?? "",
            systemImage: "waveform",
            isPresented: Binding(
                get: { nowPlaying.toastMessage != nil },
                set: { if !$0 { nowPlaying.dismissToast() } }
            )
        )
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { nowPlaying.commitProgress() }
        }
        .task { nowPlaying.restoreLastSession(context: modelContext) }
        .onAppear {
            #if DEBUG
            if ProcessInfo.processInfo.environment["BOOKREADER_SETTINGS_TAB"] != nil {
                selectedTab = 2
            }
            #endif
        }
        #if DEBUG
        .task { await openDemoIfRequested() }
        .overlay {
            if showingLlamaDemo {
                LlamaTranslationDemoView()
            } else if #available(iOS 18.0, *), showingTranslationDemo {
                AppleTranslationDemoView()
            }
        }
        #endif
    }

    #if DEBUG
    /// Screenshot and simulator evidence hook: import with `BOOKREADER_IMPORT_FILES`
    /// first, then `BOOKREADER_NOW_PLAYING_DEMO=1` opens a real session.
    private func openDemoIfRequested() async {
        let environment = ProcessInfo.processInfo.environment
        if environment["BOOKREADER_LLAMA_DEMO"] != nil {
            showingLlamaDemo = true
            return
        }
        if environment["BOOKREADER_TRANSLATION_DEMO"] != nil {
            showingTranslationDemo = true
            return
        }
        let opensSheet = environment["BOOKREADER_NOW_PLAYING_DEMO"] != nil
        guard opensSheet || environment["BOOKREADER_MINI_PLAYER_DEMO"] != nil else { return }
        let books = (try? modelContext.fetch(
            FetchDescriptor<Book>(sortBy: [SortDescriptor(\.lastOpenedAt, order: .reverse)])
        )) ?? []
        guard let book = books.first(where: { $0.textPath.map(FileManager.default.fileExists) == true }) ?? books.first else { return }
        nowPlaying.start(book: book, context: modelContext)
        guard opensSheet else { return }
        try? await Task.sleep(nanoseconds: 900_000_000)
        showingNowPlaying = true
    }
    #endif
}
