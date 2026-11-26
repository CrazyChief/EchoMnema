import SwiftUI
import UIKit

/// The in-app half of the playback session. Lock screen, AirPods and these
/// controls all read the same `NowPlayingController`; nothing here owns state.
struct NowPlayingSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(NarrationDefaults.rateKey) private var defaultRate = Double(NarrationDefaults.rate)

    @ObservedObject var controller: NowPlayingController

    @State private var cover: UIImage?
    @State private var coverFailed = false
    @State private var breathing = false
    @State private var route: SheetRoute?

    private enum SheetRoute: String, Identifiable {
        case chapters
        case voice
        var id: String { rawValue }
    }

    private var snapshot: NowPlayingController.Snapshot { controller.snapshot }

    var body: some View {
        ScrollView {
            VStack(spacing: FLXSpacing.lg) {
                artwork
                identity
                progress
                if snapshot.isFinished {
                    finished
                } else {
                    transport
                    if snapshot.isTranslating {
                        Text("Translating…")
                            .flxFont(.subheadline)
                            .foregroundStyle(theme.colors.mutedForeground)
                            .accessibilityLabel("Translating")
                    } else if snapshot.isPreparing {
                        ProgressView()
                            .tint(theme.colors.primary)
                            .accessibilityLabel("Preparing narration")
                    }
                }
                if let error = snapshot.errorMessage {
                    errorMessage(error)
                }
                actions
            }
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.top, FLXSpacing.xl)
            .padding(.bottom, FLXSpacing.xxxl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background)
        .task(id: snapshot.coverUpdatedAt) { await loadCover() }
        .onAppear { breathing = snapshot.isPlaying }
        .onChange(of: snapshot.isPlaying) { _, playing in
            breathing = playing
        }
        .flxToast(
            controller.toastMessage ?? "",
            systemImage: "waveform",
            isPresented: Binding(
                get: { controller.toastMessage != nil },
                set: { if !$0 { controller.dismissToast() } }
            )
        )
        .flxSheet(item: $route) { route in
            switch route {
            case .chapters:
                chapterList
            case .voice:
                VoicePickerSheet(
                    engine: controller.engineName,
                    voices: controller.availableVoices,
                    selectedVoiceID: controller.selectedVoiceID,
                    bookLanguage: controller.bookLanguage,
                    onSelect: controller.setVoice
                )
            }
        }
    }

    // MARK: - Cover

    @ViewBuilder
    private var artwork: some View {
        let spoken = snapshot.isPlaying && !reduceMotion
        Group {
            if let cover {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
            } else if snapshot.coverPath != nil && !coverFailed {
                theme.colors.muted
            } else {
                CoverPlaceholder(title: snapshot.title)
            }
        }
        .frame(width: 176, height: 264)
        .clipShape(RoundedRectangle(cornerRadius: theme.radius.xl))
        .flxShadow(snapshot.isPlaying ? .glow : .none)
        .scaleEffect(breathing && spoken ? 1.015 : 1)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
            value: breathing
        )
        .accessibilityHidden(true)
    }

    // MARK: - Identity

    private var identity: some View {
        VStack(spacing: FLXSpacing.xs) {
            Text(snapshot.title)
                .flxFont(.title2)
                .foregroundStyle(theme.colors.foreground)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            if !snapshot.author.isEmpty {
                Text(snapshot.author)
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .lineLimit(1)
            }
            Text(chapterLabel)
                .flxFont(.headline)
                .foregroundStyle(theme.colors.foreground)
                .multilineTextAlignment(.center)
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
    }

    private var chapterLabel: String {
        guard snapshot.chapterCount > 0 else { return "" }
        var parts = ["Chapter \(snapshot.chapterNumber) of \(snapshot.chapterCount)"]
        if !snapshot.pageLabel.isEmpty { parts.append(snapshot.pageLabel) }
        if !snapshot.chapterTitle.isEmpty,
           snapshot.chapterTitle != "Chapter \(snapshot.chapterNumber)" {
            parts.append(snapshot.chapterTitle)
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Sentence progress

    private var progress: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            HStack(spacing: FLXSpacing.sm) {
                Text("Chapter progress")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
                Spacer(minLength: FLXSpacing.sm)
                Text(sentenceLabel)
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .lineLimit(1)
            }
            SentenceTicks(
                index: snapshot.isFinished ? snapshot.sentenceCount : snapshot.sentenceIndex,
                count: snapshot.sentenceCount
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chapter progress")
        .accessibilityValue(sentenceLabel)
    }

    private var sentenceLabel: String {
        if snapshot.isFinished { return "Finished" }
        guard snapshot.sentenceCount > 0 else { return "No sentences" }
        return "Sentence \(snapshot.sentenceIndex + 1) of \(snapshot.sentenceCount)"
    }

    // MARK: - Transport

    private var transport: some View {
        HStack(spacing: FLXSpacing.xxl) {
            skipButton(
                systemImage: "backward.end.fill",
                label: "Previous sentence",
                action: controller.previousSentence
            )

            Button(action: controller.toggle) {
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
            .accessibilityHint("Sentence \(snapshot.sentenceIndex + 1) of \(snapshot.sentenceCount)")

            skipButton(
                systemImage: "forward.end.fill",
                label: "Next sentence",
                action: controller.nextSentence
            )
        }
    }

    private func skipButton(
        systemImage: String,
        label: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .flxFont(.title2)
                .foregroundStyle(theme.colors.foreground)
                .frame(width: 56, height: 56)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: - Completion

    private var finished: some View {
        VStack(spacing: FLXSpacing.md) {
            Text("Finished")
                .flxFont(.headline)
                .foregroundStyle(theme.colors.primary)
            Text("You reached the last sentence.")
                .flxFont(.body)
                .foregroundStyle(theme.colors.mutedForeground)
                .multilineTextAlignment(.center)
            FLXButton("Start over", variant: .secondary) {
                controller.restart()
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func errorMessage(_ message: String) -> some View {
        Text(message)
            .flxFont(.subheadline)
            .foregroundStyle(theme.colors.destructive)
            .multilineTextAlignment(.center)
            .accessibilityLabel("Narration problem: \(message)")
    }

    // MARK: - Secondary actions

    private var actions: some View {
        FLXCard {
            VStack(alignment: .leading, spacing: FLXSpacing.none) {
                Menu {
                    ForEach(NarrationDefaults.rateOptions, id: \.self) { option in
                        Button {
                            controller.setRate(option)
                        } label: {
                            if option == snapshot.rate {
                                Label(rateMenuText(option), systemImage: "checkmark")
                            } else {
                                Text(rateMenuText(option))
                            }
                        }
                    }
                } label: {
                    row(
                        systemImage: "gauge.with.dots.needle.33percent",
                        title: "Speed",
                        detail: rateLabel
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Speed, \(rateLabel)")
                .accessibilityHint("Changes apply at the next sentence boundary")
                FLXItemSeparator()
                Button {
                    route = .voice
                } label: {
                    row(
                        systemImage: "waveform",
                        title: "Voice",
                        detail: snapshot.voiceName.isEmpty ? "No voice" : snapshot.voiceName
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Voice, \(snapshot.voiceName.isEmpty ? "No voice" : snapshot.voiceName)")
                .accessibilityHint("Changes start at the current sentence")
                FLXItemSeparator()
                Button {
                    controller.toggleTranslation()
                } label: {
                    row(
                        systemImage: "character.bubble",
                        title: "Translation",
                        detail: snapshot.isTranslatedNarration
                            ? "On"
                            : (snapshot.canTranslate ? "Off" : "Unavailable")
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "Translation, \(snapshot.isTranslatedNarration ? "on" : "off")"
                )
                .accessibilityHint("Narrates the translation in this book")
                FLXItemSeparator()
                Button {
                    route = .chapters
                } label: {
                    FLXItem {
                        FLXItemMedia(variant: .icon) {
                            Image(systemName: "list.bullet")
                        }
                        FLXItemContent {
                            FLXItemTitle("Chapters")
                            FLXItemDescription("\(snapshot.chapterCount) chapters")
                        }
                        Image(systemName: "chevron.right")
                            .flxFont(.footnote)
                            .foregroundStyle(theme.colors.mutedForeground)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chapter list")
            }
        }
    }

    private func row(systemImage: String, title: LocalizedStringKey, detail: String) -> some View {
        FLXItem {
            FLXItemMedia(variant: .icon) {
                Image(systemName: systemImage)
            }
            FLXItemContent {
                FLXItemTitle(title)
            }
            Text(detail)
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private var rateLabel: String {
        rateText(snapshot.rate)
    }
    private func rateText(_ rate: Float) -> String {
        "\(rate.formatted(.number.precision(.fractionLength(1...2))))×"
    }
    private func rateMenuText(_ rate: Float) -> String {
        rate == Float(defaultRate) ? "\(rateText(rate)) · Default" : rateText(rate)
    }

    // MARK: - Chapter list

    private var chapterList: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.lg) {
            Text("Chapters")
                .flxFont(.title2)
                .foregroundStyle(theme.colors.foreground)
                .padding(.horizontal, FLXSpacing.lg)
                .padding(.top, FLXSpacing.xl)

            ScrollView {
                FLXCard {
                    VStack(alignment: .leading, spacing: FLXSpacing.none) {
                        ForEach(snapshot.chapters) { chapter in
                            if chapter.id != snapshot.chapters.first?.id {
                                FLXItemSeparator()
                            }
                            Button {
                                controller.seek(toChapter: chapter.id)
                                route = nil
                            } label: {
                                FLXItem {
                                    FLXItemContent {
                                        FLXItemTitle(chapter.title)
                                        FLXItemDescription("\(chapter.sentenceCount) sentences")
                                    }
                                    if chapter.isCurrent {
                                        Text("Current")
                                            .flxFont(.caption)
                                            .foregroundStyle(theme.colors.accentForeground)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(
                                chapter.isCurrent
                                    ? "\(chapter.title), current chapter"
                                    : chapter.title
                            )
                        }
                    }
                }
                .padding(.horizontal, FLXSpacing.lg)
                .padding(.bottom, FLXSpacing.xxxl)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background)
    }

    // MARK: - Cover loading

    @MainActor
    private func loadCover() async {
        guard let path = snapshot.coverPath else {
            cover = nil
            coverFailed = false
            return
        }
        cover = nil
        coverFailed = false
        guard let bookID = snapshot.bookID else { return }
        let image = await ThumbnailCache.shared.thumbnail(
            for: bookID,
            coverPath: path,
            updatedAt: snapshot.coverUpdatedAt,
            maxPixelSize: 600
        )
        guard !Task.isCancelled else { return }
        cover = image
        coverFailed = image == nil
    }
}

/// One tick per sentence, coalesced only when the chapter has more sentences
/// than the line has pixels. The filled share still follows the exact index.
private struct SentenceTicks: View {
    @Environment(\.flxTheme) private var theme

    let index: Int
    let count: Int

    var body: some View {
        GeometryReader { geometry in
            let slots = max(1, min(count, Int(geometry.size.width / 4)))
            HStack(spacing: 2) {
                ForEach(0..<slots, id: \.self) { slot in
                    Capsule()
                        .fill(color(for: slot, slots: slots))
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 4)
    }

    private func color(for slot: Int, slots: Int) -> Color {
        guard count > 0 else { return theme.colors.muted }
        let start = Double(slot) * Double(count) / Double(slots)
        let end = Double(slot + 1) * Double(count) / Double(slots)
        let position = Double(index)
        if position >= end { return theme.colors.primary }
        if position >= start { return theme.colors.primary.opacity(0.55) }
        return theme.colors.muted
    }
}
