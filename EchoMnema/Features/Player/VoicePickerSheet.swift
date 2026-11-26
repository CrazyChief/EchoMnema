import SwiftUI

struct VoiceLanguageGroup: Identifiable, Equatable {
    let engine: String
    let language: String
    let voices: [Voice]
    var id: String { "\(engine)|\(language)" }
}

struct VoiceEngineGroup: Identifiable, Equatable {
    let engine: String
    let languages: [VoiceLanguageGroup]
    var id: String { engine }
}

/// Pure catalog rules so the sheet has one ordering and one mismatch definition.
enum VoiceCatalog {
    static func groups(engine: String, voices: [Voice]) -> [VoiceEngineGroup] {
        let languages = Dictionary(grouping: voices, by: \.language)
            .map { language, items in
                VoiceLanguageGroup(
                    engine: engine,
                    language: language,
                    voices: items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                )
            }
            .sorted { $0.language < $1.language }
        return languages.isEmpty ? [] : [VoiceEngineGroup(engine: engine, languages: languages)]
    }

    static func isLanguageMismatch(voiceLanguage: String, bookLanguage: String) -> Bool {
        let voice = primary(voiceLanguage)
        let book = primary(bookLanguage)
        guard !voice.isEmpty, !book.isEmpty, book != "und" else { return false }
        return voice != book
    }

    static func languageName(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: primary(code))?.capitalized ?? code.uppercased()
    }

    private static func primary(_ code: String) -> String {
        String(code.split(separator: "-").first ?? Substring(code)).lowercased()
    }
}

/// Voice list grouped by engine and then language. Selecting a voice applies it
/// to the current book and dismisses; a mismatch stays visible before the tap.
struct VoicePickerSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @AppStorage(NarrationDefaults.voiceKey) private var defaultVoiceID = ""

    let engine: String
    let voices: [Voice]
    let selectedVoiceID: String?
    let bookLanguage: String
    let onSelect: (Voice) -> Void

    private var groups: [VoiceEngineGroup] {
        VoiceCatalog.groups(engine: engine, voices: voices)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.xl) {
                header
                if groups.isEmpty {
                    empty
                } else {
                    ForEach(groups) { group in
                        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
                            Text(group.engine)
                                .flxFont(.headline)
                                .foregroundStyle(theme.colors.foreground)
                            ForEach(group.languages) { section in
                                languageSection(section)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, FLXSpacing.lg)
            .padding(.vertical, FLXSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: FLXSpacing.md) {
            VStack(alignment: .leading, spacing: FLXSpacing.xs) {
                Text("Voice")
                    .flxFont(.title2)
                    .foregroundStyle(theme.colors.foreground)
                Text("Changes start at the current sentence, not the chapter.")
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
            Spacer(minLength: FLXSpacing.sm)
            Button("Done") { dismiss() }
                .flxFont(.headline)
                .foregroundStyle(theme.colors.primary)
                .accessibilityLabel("Done")
        }
    }

    private func languageSection(_ section: VoiceLanguageGroup) -> some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text(VoiceCatalog.languageName(section.language))
                .flxFont(.caption)
                .foregroundStyle(theme.colors.mutedForeground)
            FLXCard {
                VStack(alignment: .leading, spacing: FLXSpacing.none) {
                    ForEach(Array(section.voices.enumerated()), id: \.element.id) { index, voice in
                        if index > 0 {
                            FLXItemSeparator()
                        }
                        row(voice)
                    }
                }
            }
        }
    }

    private func row(_ voice: Voice) -> some View {
        let selected = voice.id == selectedVoiceID
        let mismatch = VoiceCatalog.isLanguageMismatch(
            voiceLanguage: voice.language,
            bookLanguage: bookLanguage
        )
        return Button {
            onSelect(voice)
            dismiss()
        } label: {
            FLXItem {
                FLXItemContent {
                    HStack(spacing: FLXSpacing.sm) {
                        FLXItemTitle(voice.name)
                        if voice.id == defaultVoiceID {
                            FLXBadge("Default", variant: .secondary)
                        }
                    }
                    FLXItemDescription(genderLabel(voice.gender))
                    if mismatch {
                        FLXBadge(mismatchLabel(voice.language), variant: .secondary)
                    }
                }
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.primary)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(voice, mismatch: mismatch))
        .accessibilityValue(selected ? "Selected" : "")
    }

    private func genderLabel(_ gender: Voice.Gender) -> String {
        switch gender {
        case .female: "Female"
        case .male: "Male"
        case .neutral: "Neutral"
        }
    }

    private func mismatchLabel(_ voiceLanguage: String) -> String {
        "Voice is \(VoiceCatalog.languageName(voiceLanguage)), text is \(VoiceCatalog.languageName(bookLanguage))"
    }

    private func accessibilityLabel(_ voice: Voice, mismatch: Bool) -> String {
        var parts = [voice.name, genderLabel(voice.gender)]
        if selectedVoiceID == voice.id {
            parts.append("Selected")
        }
        if voice.id == defaultVoiceID {
            parts.append("Default")
        }
        if mismatch {
            parts.append(mismatchLabel(voice.language))
        }
        return parts.joined(separator: ", ")
    }

    private var empty: some View {
        FLXCard {
            VStack(alignment: .leading, spacing: FLXSpacing.xs) {
                FLXItemTitle("No voices installed")
                FLXItemDescription("Download a narration model in Settings to choose a voice.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(FLXSpacing.lg)
        }
    }
}
