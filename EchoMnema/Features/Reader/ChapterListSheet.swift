import SwiftData
import SwiftUI

/// Chapter index for the reader: the current chapter gets the soft emerald
/// surface, completion is a dot backed by an accessible value.
struct ChapterListSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let book: Book
    let currentChapter: Int
    let onSelect: (Int) -> Void

    private var chapters: [Chapter] {
        book.chapters.sorted { $0.index < $1.index }
    }

    var body: some View {
        FLXList {
            Section {
                ForEach(chapters) { chapter in
                    row(chapter)
                }
            } header: {
                Text("Chapters")
                    .flxFont(.headline)
                    .foregroundStyle(theme.colors.foreground)
                    .textCase(nil)
            }
        }
        .listStyle(.plain)
    }

    private func row(_ chapter: Chapter) -> some View {
        let isCurrent = chapter.index == currentChapter
        let isCompleted = completion(for: chapter)

        return Button {
            onSelect(chapter.index)
            dismiss()
        } label: {
            FLXItem {
                FLXItemMedia(variant: .icon) {
                    Image(systemName: "book")
                }
                FLXItemContent {
                    FLXItemTitle(title(for: chapter))
                    FLXItemDescription(
                        isCurrent
                            ? "\(chapter.wordCount.formatted()) words · Current"
                            : "\(chapter.wordCount.formatted()) words"
                    )
                }
                Circle()
                    .fill(isCompleted ? theme.colors.primary : theme.colors.mutedForeground.opacity(0.35))
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title(for: chapter)), \(chapter.wordCount.formatted()) words")
        .accessibilityValue(
            isCompleted ? "Completed" : (isCurrent ? "Current chapter" : "Not started")
        )
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(isCurrent ? theme.colors.primary.opacity(0.12) : Color.clear)
    }

    private func title(for chapter: Chapter) -> String {
        chapter.title ?? "Chapter \(chapter.index + 1)"
    }

    /// Only the current position is persisted, so anything before it counts as
    /// completed and `finished` covers the last chapter.
    private func completion(for chapter: Chapter) -> Bool {
        guard let progress = book.progress else { return false }
        if progress.finished { return true }
        return chapter.index < progress.chapterIndex
    }
}
