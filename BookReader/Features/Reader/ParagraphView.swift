import SwiftUI
import UIKit

/// One paragraph of sentence views that flow like inline text.
struct ParagraphView: View {
    let paragraph: Paragraph
    let readingSize: CGFloat
    let readingLineHeight: CGFloat
    let readingFont: FLXReadingFont
    let activeSentence: SentenceID?
    let onSeek: (SentenceID) -> Void

    var body: some View {
        SentenceFlowLayout(horizontalSpacing: FLXSpacing.xs / 2) {
            ForEach(paragraph.sentences, id: \.id) { sentence in
                SentenceView(
                    sentence: sentence,
                    readingSize: readingSize,
                    readingLineHeight: readingLineHeight,
                    readingFont: readingFont,
                    isActive: sentence.id == activeSentence,
                    onSeek: onSeek
                )
                .id(sentence.id)
            }
        }
    }
}

/// One sentence as body text with the active highlight. Shared with
/// `TranslatedParagraphView`, where the same `SentenceID` renders the
/// translated text instead.
struct SentenceView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let sentence: Sentence
    /// Replaces the original for a translated rendering; nil renders the source.
    var text: String? = nil
    let readingSize: CGFloat
    let readingLineHeight: CGFloat
    let readingFont: FLXReadingFont
    let isActive: Bool
    let onSeek: (SentenceID) -> Void

    private var displayText: String { text ?? sentence.text }

    var body: some View {
        Text(displayText)
            .flxReading(size: readingSize, family: readingFont, lineHeight: readingLineHeight)
            .foregroundStyle(theme.colors.foreground)
            .padding(.horizontal, FLXSpacing.xs / 2)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: theme.radius.sm, style: .continuous)
                        .fill(theme.colors.primary.opacity(0.12))
                        .overlay(alignment: .leading) {
                            // 3 pt leading marker, the only glow on the reading surface.
                            Capsule()
                                .fill(theme.colors.primary)
                                .frame(width: FLXReading.markerWidth)
                                .flxShadow(.glowStrong)
                        }
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isActive)
            .contentShape(Rectangle())
            .onTapGesture { onSeek(sentence.id) }
            .onLongPressGesture(minimumDuration: 0.5) { copy() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(displayText)
            .accessibilityHint("Read from this sentence")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "Copy") { copy() }
    }

    private func copy() {
        UIPasteboard.general.string = displayText
    }
}
