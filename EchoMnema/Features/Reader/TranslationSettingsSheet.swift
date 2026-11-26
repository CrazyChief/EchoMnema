import SwiftUI

/// RK7: a target language is offered only when both the translation engine and
/// the active narration model can handle it. Narration models ship in three
/// language configurations today, so the active model's voice list is the
/// limiting side.
enum TranslationTargets {
    static let names = ["uk": "Ukrainian", "en": "English"]

    static func ttsLanguages(modelID: String?) -> [String] {
        switch modelID {
        case "piper-uk-medium": ["uk"]
        case "piper-en-medium": ["en"]
        default: ["uk", "en"] // Supertonic 3, the primary narrator, and the safe default.
        }
    }

    static func available(sourceLanguage: String, ttsModelID: String?) -> [String] {
        let source = String(sourceLanguage.prefix(2)).lowercased()
        return ttsLanguages(modelID: ttsModelID).filter { $0 != source }
    }

    static func name(_ code: String) -> String {
        names[code] ?? code.uppercased()
    }

    static func voiceName(_ modelID: String?) -> String {
        switch modelID {
        case "piper-uk-medium": "Piper Ukrainian"
        case "piper-en-medium": "Piper English"
        default: "Supertonic 3"
        }
    }
}

enum TranslationEngineSupport {
    static func isEnabled(_ engineID: String?) -> Bool {
        guard let engineID, !engineID.isEmpty else { return false }
        return engineID != "off"
    }

    /// Apple's framework ignores free-form instructions; Qwen3 uses them.
    static func supportsPrompt(_ engineID: String?) -> Bool {
        engineID?.hasPrefix("qwen3") == true
    }
}

/// Per-book translation display mode, target language and style note. The
/// prompt field stays visible but disabled when the engine cannot use it, so
/// the limitation is named instead of silently discarding the text.
struct TranslationSettingsSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let targetOptions: [String]
    let supportsPrompt: Bool
    let voiceName: String
    let onSave: (TranslationDisplayMode, String, String) -> Void

    @State private var mode: TranslationDisplayMode
    @State private var target: String
    @State private var prompt: String

    init(
        mode: TranslationDisplayMode,
        target: String,
        prompt: String,
        targetOptions: [String],
        supportsPrompt: Bool,
        voiceName: String,
        onSave: @escaping (TranslationDisplayMode, String, String) -> Void
    ) {
        _mode = State(initialValue: mode)
        _target = State(
            initialValue: targetOptions.contains(target) ? target : (targetOptions.first ?? target)
        )
        _prompt = State(initialValue: prompt)
        self.targetOptions = targetOptions
        self.supportsPrompt = supportsPrompt
        self.voiceName = voiceName
        self.onSave = onSave
    }

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.xl) {
                    displayMode
                    targetLanguage
                    instructions
                }
                .padding(FLXSpacing.xl)
            }
            footer
        }
        .background(theme.colors.background.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text("Translation")
                .flxFont(.title2, weight: .semibold)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)
            Text("Display and language apply to this book.")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FLXSpacing.xl)
    }

    private var displayMode: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Text("Display mode")
                .flxFont(.subheadline, weight: .medium)
                .foregroundStyle(theme.colors.foreground)
            FLXSegmentedControl("Display mode", selection: $mode) {
                ForEach(TranslationDisplayMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            Text(modeExplanation)
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
    }

    private var modeExplanation: String {
        switch mode {
        case .translated:
            "Only the translation is read, and the spoken translation is highlighted."
        case .interleaved:
            "The original stays above, muted, with the translation below it."
        case .original:
            "Tap a sentence to reveal its translation in place."
        }
    }

    @ViewBuilder
    private var targetLanguage: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Text("Translate to")
                .flxFont(.subheadline, weight: .medium)
                .foregroundStyle(theme.colors.foreground)

            if targetOptions.isEmpty {
                Text("\(voiceName) cannot speak a language this book can be translated into. Choose another voice in the player.")
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
            } else {
                FLXPicker("Language", selection: $target) {
                    ForEach(targetOptions, id: \.self) { code in
                        Text(TranslationTargets.name(code)).tag(code)
                    }
                }
                Text("Only languages \(voiceName) can speak are listed.")
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
        }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Text("Instructions")
                .flxFont(.subheadline, weight: .medium)
                .foregroundStyle(theme.colors.foreground)
            FLXTextField("For example: keep character names unchanged", text: $prompt)
                .disabled(!supportsPrompt)
            Text(
                supportsPrompt
                    ? "Sent with every sentence. Changing it rebuilds translations from your current sentence."
                    : "This engine does not support extra instructions. Choose a Qwen3 model to use a style note."
            )
            .flxFont(.subheadline)
            .foregroundStyle(theme.colors.mutedForeground)
        }
    }

    private var footer: some View {
        FLXButton("Save", variant: .primary) {
            onSave(mode, target, prompt)
            dismiss()
        }
        .padding(FLXSpacing.xl)
    }
}
