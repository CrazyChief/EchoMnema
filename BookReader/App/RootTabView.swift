import SwiftData
import SwiftUI
import UIKit

/// Root shell. Three independent stacks over one shared mini-player inset.
/// The Ember theme is applied once above this view, in `BookReaderApp`.
struct RootTabView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var nowPlaying: NowPlayingController

    @State private var showingNowPlaying = false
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
        FLXTabView {
            NavigationStack { LibraryView() }
                .tabItem { Label("Library", systemImage: "books.vertical") }

            NavigationStack { ListeningView() }
                .tabItem { Label("Listening", systemImage: "headphones") }

            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .safeAreaInset(edge: .bottom, spacing: FLXSpacing.none) {
            MiniPlayerSlot(isPresented: $showingNowPlaying)
        }
        .background(theme.colors.background)
        .flxSheet(isPresented: $showingNowPlaying) {
            NowPlayingSheet(controller: nowPlaying)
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
        if ProcessInfo.processInfo.environment["BOOKREADER_LLAMA_DEMO"] != nil {
            showingLlamaDemo = true
            return
        }
        if ProcessInfo.processInfo.environment["BOOKREADER_TRANSLATION_DEMO"] != nil {
            showingTranslationDemo = true
            return
        }
        guard ProcessInfo.processInfo.environment["BOOKREADER_NOW_PLAYING_DEMO"] != nil else { return }
        guard let book = try? modelContext.fetch(
            FetchDescriptor<Book>(sortBy: [SortDescriptor(\.lastOpenedAt, order: .reverse)])
        ).first else { return }
        nowPlaying.start(book: book, context: modelContext)
        try? await Task.sleep(nanoseconds: 900_000_000)
        showingNowPlaying = true
    }
    #endif
}

/// The bar's artwork is the real cover when one exists; the placeholder is
/// only the honest fallback, never a stand-in for a cover we already have.
private struct MiniCover: View {
    @Environment(\.flxTheme) private var theme

    let snapshot: NowPlayingController.Snapshot
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if snapshot.coverPath != nil && !failed {
                theme.colors.muted
            } else {
                CoverPlaceholder(title: snapshot.title)
            }
        }
        .task(id: snapshot.coverUpdatedAt) { await load() }
    }

    @MainActor
    private func load() async {
        guard let path = snapshot.coverPath, let bookID = snapshot.bookID else {
            image = nil
            failed = false
            return
        }
        image = nil
        failed = false
        let loaded = await ThumbnailCache.shared.thumbnail(
            for: bookID,
            coverPath: path,
            updatedAt: snapshot.coverUpdatedAt,
            maxPixelSize: 120
        )
        guard !Task.isCancelled else { return }
        image = loaded
        failed = loaded == nil
    }
}

/// Docked above the tab bar on every tab. One inset for all tabs means a
/// session is never re-parented (and never restarted) when tabs change.
private struct MiniPlayerSlot: View {
    @Environment(\.flxTheme) private var theme
    @EnvironmentObject private var nowPlaying: NowPlayingController
    @Binding var isPresented: Bool

    private var snapshot: NowPlayingController.Snapshot { nowPlaying.snapshot }

    var body: some View {
        if snapshot.hasSession {
            HStack(spacing: FLXSpacing.md) {
                MiniCover(snapshot: snapshot)
                    .frame(width: 34, height: 51)
                    .clipShape(RoundedRectangle(cornerRadius: theme.radius.sm))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: FLXSpacing.xs) {
                    Text(snapshot.title)
                        .flxFont(.subheadline, weight: .semibold)
                        .foregroundStyle(theme.colors.foreground)
                        .lineLimit(1)
                    Text(snapshot.isTranslating ? "Translating…" : snapshot.chapterTitle)
                        .flxFont(.caption)
                        .foregroundStyle(theme.colors.mutedForeground)
                        .lineLimit(1)
                }

                Spacer(minLength: FLXSpacing.sm)

                Button(action: nowPlaying.toggle) {
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .flxFont(.headline)
                        .foregroundStyle(theme.colors.foreground)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(snapshot.isPlaying ? "Pause" : "Play")
            }
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.vertical, FLXSpacing.sm)
            .background(theme.colors.card)
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.lg))
            .flxShadow(snapshot.isPlaying ? .glow : .none)
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.bottom, FLXSpacing.sm)
            .contentShape(Rectangle())
            .onTapGesture { isPresented = true }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens Now Playing")
        }
    }
}
