import Combine
import SwiftUI

/// Three ways a translated book can be read. The value is stored per book on
/// `BookSettings.translationDisplayMode`.
enum TranslationDisplayMode: String, CaseIterable, Identifiable {
    case translated
    case interleaved
    case original

    var id: String { rawValue }

    var title: String {
        switch self {
        case .translated: "Translated"
        case .interleaved: "Interleaved"
        case .original: "Original"
        }
    }

    static func stored(_ raw: String?) -> TranslationDisplayMode {
        raw.flatMap(TranslationDisplayMode.init(rawValue:)) ?? .interleaved
    }
}

/// A paragraph where the translated sentence keeps the original `SentenceID`,
/// so the spoken cursor still highlights the line it is reading.
struct TranslatedParagraphView: View {
    @Environment(\.flxTheme) private var theme

    let paragraph: Paragraph
    let mode: TranslationDisplayMode
    let translations: [SentenceID: String]
    let tappedSentence: SentenceID?
    let readingSize: CGFloat
    let readingLineHeight: CGFloat
    let readingFont: FLXReadingFont
    let activeSentence: SentenceID?
    let onSeek: (SentenceID) -> Void

    var body: some View {
        switch mode {
        case .translated:
            translatedFlow
        case .interleaved:
            interleaved
        case .original:
            originalFlow
        }
    }

    private var translatedFlow: some View {
        SentenceFlowLayout(horizontalSpacing: FLXSpacing.xs / 2) {
            ForEach(paragraph.sentences, id: \.id) { sentence in
                translated(sentence)
                    .id(sentence.id)
            }
        }
    }

    /// The source paragraph stays above, muted; the translation below keeps the
    /// per-sentence highlight and tap targets.
    private var interleaved: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Text(paragraph.sentences.map(\.text).joined(separator: " "))
                .flxReading(size: readingSize, family: readingFont, lineHeight: readingLineHeight)
                .foregroundStyle(theme.colors.mutedForeground)

            translatedFlow
        }
    }

    private var originalFlow: some View {
        SentenceFlowLayout(horizontalSpacing: FLXSpacing.xs / 2) {
            ForEach(paragraph.sentences, id: \.id) { sentence in
                Group {
                    if sentence.id == tappedSentence, let text = translations[sentence.id] {
                        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
                            source(sentence)
                            Text(text)
                                .flxReading(size: readingSize, family: readingFont, lineHeight: readingLineHeight)
                                .foregroundStyle(theme.colors.accentForeground)
                                .padding(FLXSpacing.sm)
                                .background(
                                    theme.colors.accent,
                                    in: RoundedRectangle(cornerRadius: theme.radius.sm, style: .continuous)
                                )
                        }
                    } else {
                        source(sentence)
                    }
                }
                .id(sentence.id)
            }
        }
    }

    private func source(_ sentence: Sentence) -> some View {
        SentenceView(
            sentence: sentence,
            readingSize: readingSize,
            readingLineHeight: readingLineHeight,
            readingFont: readingFont,
            isActive: sentence.id == activeSentence,
            onSeek: onSeek
        )
    }

    @ViewBuilder
    private func translated(_ sentence: Sentence) -> some View {
        if let text = translations[sentence.id] {
            SentenceView(
                sentence: sentence,
                text: text,
                readingSize: readingSize,
                readingLineHeight: readingLineHeight,
                readingFont: readingFont,
                isActive: sentence.id == activeSentence,
                onSeek: onSeek
            )
        } else {
            Text("Translating…")
                .flxReading(size: readingSize, family: readingFont, lineHeight: readingLineHeight)
                .foregroundStyle(theme.colors.mutedForeground)
                .padding(.horizontal, FLXSpacing.xs / 2)
                .accessibilityLabel("Translating")
        }
    }
}

/// Owns the one iOS 18 Apple engine a reader may host, without making the
/// iOS 17 deployment target reference an unavailable type.
@MainActor
final class AppleTranslationBridge: ObservableObject {
    private var storage: AnyObject?
    private var observation: AnyCancellable?

    init() {
        guard #available(iOS 18.0, *) else { return }
        let engine = AppleTranslationEngine()
        storage = engine
        // `translationTask` must see a new configuration on the next body pass.
        observation = engine.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
        }
    }

    var engine: TranslationEngine? {
        storage as? TranslationEngine
    }

    @ViewBuilder
    func host<Content: View>(_ content: Content) -> some View {
        if #available(iOS 18.0, *), let engine = storage as? AppleTranslationEngine {
            content.appleTranslationHost(engine)
        } else {
            content
        }
    }
}
