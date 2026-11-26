import SwiftUI

/// The Listening tab is the session's home when the sheet is closed: what is
/// playing, and one action to reopen the full transport.
struct ListeningView: View {
    @Environment(\.flxTheme) private var theme
    @EnvironmentObject private var nowPlaying: NowPlayingController

    @State private var showingNowPlaying = false

    private var snapshot: NowPlayingController.Snapshot { nowPlaying.snapshot }

    var body: some View {
        Group {
            if snapshot.hasSession {
                session
            } else {
                empty
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Listening")
        .onAppear(perform: nowPlaying.showMiniPlayer)
        .flxSheet(isPresented: $showingNowPlaying) {
            NowPlayingSheet(controller: nowPlaying)
        }
    }

    private var session: some View {
        VStack(spacing: FLXSpacing.xl) {
            CoverPlaceholder(title: snapshot.title)
                .frame(width: 144, height: 216)
                .clipShape(RoundedRectangle(cornerRadius: theme.radius.lg))
                .flxShadow(snapshot.isPlaying ? .glow : .none)
                .accessibilityHidden(true)

            VStack(spacing: FLXSpacing.xs) {
                Text(snapshot.title)
                    .flxFont(.title2)
                    .foregroundStyle(theme.colors.foreground)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                Text(snapshot.chapterTitle)
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .lineLimit(2)
            }

            HStack(spacing: FLXSpacing.xxl) {
                Button(action: nowPlaying.previousSentence) {
                    Image(systemName: "backward.end.fill")
                        .flxFont(.title2)
                        .foregroundStyle(theme.colors.foreground)
                        .frame(width: 56, height: 56)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Previous sentence")

                Button(action: nowPlaying.toggle) {
                    Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
                        .flxFont(.title2, weight: .semibold)
                        .foregroundStyle(theme.colors.primaryForeground)
                        .frame(width: 56, height: 56)
                        .background(theme.colors.primary)
                        .clipShape(Circle())
                        .flxShadow(.glowStrong)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(snapshot.isPlaying ? "Pause" : "Play")

                Button(action: nowPlaying.nextSentence) {
                    Image(systemName: "forward.end.fill")
                        .flxFont(.title2)
                        .foregroundStyle(theme.colors.foreground)
                        .frame(width: 56, height: 56)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Next sentence")
            }

            FLXButton("Open Now Playing", variant: .secondary) {
                showingNowPlaying = true
            }
        }
        .padding(FLXSpacing.xl)
    }

    private var empty: some View {
        FLXEmpty {
            FLXEmptyHeader {
                FLXEmptyMedia(variant: .icon) {
                    Image(systemName: "headphones")
                }
                FLXEmptyTitle("Nothing playing")
                FLXEmptyDescription("Open a book and choose Listen to start narration.")
            }
        }
        .padding(FLXSpacing.xl)
    }
}
