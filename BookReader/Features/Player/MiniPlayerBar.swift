import SwiftUI
import UIKit

/// Docked above the tab bar on every root tab. Each tab owns its inset, so the
/// floating iOS 26 tab bar never lays this bar over its own labels.
struct MiniPlayerBar: View {
    @Environment(\.flxTheme) private var theme
    @EnvironmentObject private var nowPlaying: NowPlayingController

    let onOpen: () -> Void

    private var snapshot: NowPlayingController.Snapshot { nowPlaying.snapshot }

    var body: some View {
        if snapshot.hasSession && !nowPlaying.isMiniPlayerDismissed {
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

                Button(action: nowPlaying.dismissMiniPlayer) {
                    Image(systemName: "xmark")
                        .flxFont(.subheadline, weight: .semibold)
                        .foregroundStyle(theme.colors.mutedForeground)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss mini player")
                .accessibilityHint("Narration keeps playing")
            }
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.vertical, FLXSpacing.sm)
            .background(theme.colors.card)
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.lg))
            .flxShadow(snapshot.isPlaying ? .glow : .none)
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.bottom, FLXSpacing.sm)
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mini-player")
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens Now Playing")
        }
    }
}

extension View {
    /// One shared controller per tab: re-parenting the bar cannot restart audio.
    func miniPlayerDock(onOpen: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom, spacing: FLXSpacing.none) {
            MiniPlayerBar(onOpen: onOpen)
        }
    }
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
