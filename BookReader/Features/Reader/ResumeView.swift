import SwiftUI

/// Interim resume destination until T025 ships `ReaderView`: it resolves the
/// persisted `(chapterIndex, sentenceIndex)` and shows that exact sentence, so
/// Continue never falls back to the beginning of the book.
struct ResumeView: View {
    @Environment(\.flxTheme) private var theme

    let book: Book
    let position: ReadingPosition

    @State private var sentence: String?
    @State private var loadFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.xl) {
                header
                sentenceCard
                Text(position.sentenceLabel)
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
            .padding(FLXSpacing.lg)
            .padding(.bottom, FLXSpacing.xxl)
        }
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: position) { await loadSentence() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text("\(position.chapterLabel) · \(percent)%")
                .flxFont(.caption)
                .foregroundStyle(theme.colors.mutedForeground)

            Text(position.chapterTitle ?? "Chapter \(position.chapterNumber)")
                .flxFont(.title2)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var sentenceCard: some View {
        FLXCard {
            Group {
                if let sentence {
                    Text(sentence)
                        .flxFont(.title3)
                        .foregroundStyle(theme.colors.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                } else if loadFailed {
                    Text("The extracted text for this book is unavailable.")
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.mutedForeground)
                } else {
                    HStack(spacing: FLXSpacing.sm) {
                        FLXProgressView()
                        Text("Opening at the saved sentence…")
                            .flxFont(.subheadline)
                            .foregroundStyle(theme.colors.mutedForeground)
                    }
                }
            }
        }
    }

    private var percent: Int {
        Int((BookTile.progressFraction(for: book) * 100).rounded())
    }

    @MainActor
    private func loadSentence() async {
        guard let textPath = book.textPath else {
            loadFailed = true
            return
        }

        let target = position.sentenceID
        let text = await Task.detached(priority: .userInitiated) { () -> String? in
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: textPath)),
                  let document = try? JSONDecoder().decode(BookDocument.self, from: data)
            else { return nil }
            return document.sentence(at: target)?.text
        }.value

        guard !Task.isCancelled else { return }
        sentence = text
        loadFailed = text == nil
    }
}
