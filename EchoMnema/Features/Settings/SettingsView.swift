import SwiftData
import SwiftUI

/// Global defaults in the blueprint order: Reading → Narration → Translation →
/// Models & storage → About. Per-book overrides stay with the book, so each
/// section names what a global change does not touch.
struct SettingsView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \InstalledModel.id) private var installedModels: [InstalledModel]

    @AppStorage(FLXReading.Defaults.sizeKey) private var readingSize = Double(FLXReading.defaultSize)
    @AppStorage(FLXReading.Defaults.lineHeightKey) private var readingLineHeight = Double(FLXReading.lineHeightFactor)
    @AppStorage(FLXReading.Defaults.fontKey) private var readingFont = FLXReadingFont.serif.rawValue

    @AppStorage(NarrationDefaults.voiceKey) private var narrationVoice = ""
    @AppStorage(NarrationDefaults.rateKey) private var narrationRate = Double(NarrationDefaults.rate)
    @AppStorage(NarrationDefaults.prefetchKey) private var prefetchDepth = NarrationDefaults.prefetchDepth
    @AppStorage("models.active.tts") private var activeTTS = ""

    @AppStorage(TranslationDefaults.engineKey) private var translationEngine = TranslationDefaults.off
    @AppStorage(TranslationDefaults.targetKey) private var translationTarget = TranslationDefaults.automatic
    @AppStorage(TranslationDefaults.promptKey) private var translationPrompt = ""

    @State private var storage = SettingsStorage()
    @State private var pendingPurge: PurgeCategory?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.xxl) {
                    reading.id("reading")
                    narration.id("narration")
                    translation.id("translation")
                    modelsAndStorage.id("storage")
                    about.id("about")
                }
                .padding(FLXSpacing.xl)
            }
            .task {
                await storage.refresh()
                await scrollIfRequested(proxy)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Settings")
        .onAppear { Task { await storage.refresh() } }
        .alert(
            pendingPurge?.title ?? "",
            isPresented: Binding(
                get: { pendingPurge != nil },
                set: { if !$0 { pendingPurge = nil } }
            ),
            presenting: pendingPurge
        ) { category in
            Button(category.action, role: .destructive) {
                pendingPurge = nil
                Task {
                    await storage.purge(category, context: modelContext)
                    if category == .models { activeTTS = "" }
                }
            }
            Button("Cancel", role: .cancel) { pendingPurge = nil }
        } message: { category in
            Text(category.message)
        }
    }

    // MARK: - Reading

    private var reading: some View {
        SettingsSection(
            title: "Reading",
            footnote: "Defaults only. A book with its own typography keeps it — change or reset that in the reader."
        ) {
            FLXItem(size: .small) {
                FLXItemContent {
                    HStack(spacing: FLXSpacing.sm) {
                        FLXItemTitle("Text size")
                        Spacer(minLength: FLXSpacing.sm)
                        SettingsValue(text: "\(Int(readingSize)) pt")
                    }
                    FLXSlider(
                        "Text size",
                        value: $readingSize,
                        in: Double(FLXReading.minSize)...Double(FLXReading.maxSize),
                        step: 1
                    )
                }
            }
            FLXItem(size: .small) {
                FLXItemContent {
                    HStack(spacing: FLXSpacing.sm) {
                        FLXItemTitle("Line height")
                        Spacer(minLength: FLXSpacing.sm)
                        SettingsValue(text: String(format: "%.2f×", readingLineHeight))
                    }
                    FLXSlider(
                        "Line height",
                        value: $readingLineHeight,
                        in: Double(FLXReading.minLineHeight)...Double(FLXReading.maxLineHeight),
                        step: 0.05
                    )
                }
            }
            SettingsRow(title: "Typeface", detail: "Serif is the book face; sans is for dense text.") {
                FLXPicker(selection: $readingFont) {
                    ForEach(FLXReadingFont.allCases) { font in
                        Text(font.title).tag(font.rawValue)
                    }
                } label: {
                    SettingsValue(text: readingFontFamily.title)
                }
            }
        }
    }

    private var readingFontFamily: FLXReadingFont {
        FLXReadingFont(rawValue: readingFont) ?? .serif
    }

    // MARK: - Narration

    private var narration: some View {
        SettingsSection(
            title: "Narration",
            footnote: "Applies to the next playback. A book that chose its own voice or speed keeps it."
        ) {
            NavigationLink {
                ModelManagerView()
            } label: {
                FLXItem(size: .small) {
                    FLXItemContent {
                        FLXItemTitle("Narration model")
                        FLXItemDescription("Engine and downloaded model.")
                    }
                    FLXItemActions {
                        SettingsValue(text: activeTTSInstalled ? NarrationModelName.name(activeTTSID) : "Not downloaded")
                        Image(systemName: "chevron.right")
                            .flxFont(.footnote)
                            .foregroundStyle(theme.colors.mutedForeground)
                    }
                }
            }
            .buttonStyle(.plain)

            SettingsRow(title: "Voice", detail: voiceHint) {
                FLXPicker(selection: $narrationVoice) {
                    Text("Automatic").tag("")
                    ForEach(voiceOptions) { voice in
                        Text(voiceLabel(voice)).tag(voice.id)
                    }
                } label: {
                    SettingsValue(text: selectedVoice?.name ?? "Automatic")
                }
                .disabled(voiceOptions.isEmpty)
            }

            SettingsRow(title: "Speed", detail: "Changes start at the next sentence.") {
                FLXPicker(selection: $narrationRate) {
                    ForEach(NarrationDefaults.rateOptions, id: \.self) { rate in
                        Text(rateLabel(rate)).tag(Double(rate))
                    }
                } label: {
                    SettingsValue(text: rateLabel(Float(narrationRate)))
                }
            }

            SettingsRow(title: "Audio prefetch", detail: "Buffers kept ahead of the voice.") {
                FLXPicker(selection: $prefetchDepth) {
                    ForEach(NarrationDefaults.prefetchRange, id: \.self) { depth in
                        Text("\(depth) sentences").tag(depth)
                    }
                } label: {
                    SettingsValue(
                        text: "\(min(max(prefetchDepth, NarrationDefaults.prefetchRange.lowerBound), NarrationDefaults.prefetchRange.upperBound)) sentences"
                    )
                }
            }
        }
    }

    private var activeTTSID: String {
        activeTTS.isEmpty ? "supertonic-3" : activeTTS
    }

    private var activeTTSInstalled: Bool {
        installedModels.contains { $0.id == activeTTSID && $0.kind == ModelKind.tts.rawValue }
    }

    private var voiceOptions: [Voice] {
        NarrationVoiceCatalog.voices(modelID: activeTTSID)
    }

    private var selectedVoice: Voice? {
        voiceOptions.first { $0.id == narrationVoice }
    }

    private var voiceHint: String {
        if voiceOptions.isEmpty {
            return "Download the model to list its voices."
        }
        return "Preset voices for \(NarrationModelName.name(activeTTSID))."
    }

    private func voiceLabel(_ voice: Voice) -> String {
        "\(voice.name) · \(VoiceCatalog.languageName(voice.language))"
    }

    private func rateLabel(_ rate: Float) -> String {
        rate == rate.rounded() ? String(format: "%.1f×", rate) : String(format: "%.2f×", rate)
    }

    // MARK: - Translation

    private var translation: some View {
        SettingsSection(
            title: "Translation",
            footnote: "Applies when a book is next opened. A book with its own engine, language or prompt keeps it."
        ) {
            SettingsRow(title: "Engine", detail: translationEngineHint) {
                FLXPicker(selection: $translationEngine) {
                    ForEach(translationEngineOptions, id: \.id) { engine in
                        Text(engine.name).tag(engine.id)
                    }
                } label: {
                    SettingsValue(text: TranslationDefaults.engineName(translationEngine))
                }
            }

            SettingsRow(title: "Target language", detail: "Automatic follows the active voice.") {
                FLXPicker(selection: $translationTarget) {
                    ForEach(TranslationDefaults.targetIDs, id: \.self) { target in
                        Text(TranslationDefaults.targetName(target)).tag(target)
                    }
                } label: {
                    SettingsValue(text: TranslationDefaults.targetName(translationTarget))
                }
            }

            FLXItem(size: .small) {
                FLXItemContent {
                    FLXItemTitle("Default prompt")
                    FLXItemDescription("Used when a book has no prompt of its own. Qwen3 applies it; Apple ignores it.")
                    FLXTextEditor(
                        "Style, tone or terms…",
                        text: $translationPrompt,
                        size: .small
                    )
                }
            }
        }
    }

    private var translationEngineHint: String {
        if translationEngine == TranslationDefaults.off {
            return "No book translates until you turn it on here or in the reader."
        }
        if TranslationDefaults.engines.contains(where: { $0.id == translationEngine }),
           translationEngine != "apple",
           !installedTranslationIDs.contains(translationEngine) {
            return "This model is not installed. Download it in Models & storage."
        }
        return "Apple is built in; Qwen3 needs its downloaded model."
    }

    private var translationEngineOptions: [TranslationDefaults.EngineOption] {
        let available = Set(installedTranslationIDs + [TranslationDefaults.off, "apple"])
        var options = TranslationDefaults.engines.filter { available.contains($0.id) }
        if !options.contains(where: { $0.id == translationEngine }) {
            options.append(TranslationDefaults.EngineOption(
                id: translationEngine,
                name: TranslationDefaults.engineName(translationEngine)
            ))
        }
        return options
    }

    private var installedTranslationIDs: [String] {
        installedModels
            .filter { $0.kind == ModelKind.translation.rawValue }
            .map(\.id)
    }

    // MARK: - Models and storage

    private var modelsAndStorage: some View {
        SettingsSection(
            title: "Models & storage",
            footnote: "Caches can be rebuilt. Books, highlights and reading progress are never removed. Purge audio while listening keeps the sentence already in memory."
        ) {
            FLXItem(size: .small) {
                FLXItemContent {
                    HStack(spacing: FLXSpacing.sm) {
                        FLXItemTitle("Models")
                        Spacer(minLength: FLXSpacing.sm)
                        SettingsValue(text: SettingsStorage.formatted(storage.usage.modelBytes))
                    }
                    Text("Downloaded narration and translation models.")
                        .flxFont(.subheadline)
                        .foregroundStyle(theme.colors.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                }
                FLXItemActions {
                    Button("Delete all", role: .destructive) { pendingPurge = .models }
                        .flxFont(.callout, weight: .medium)
                        .foregroundStyle(theme.colors.destructive)
                        .buttonStyle(.plain)
                        .disabled(storage.usage.modelBytes == 0)
                        .opacity(storage.usage.modelBytes == 0 ? FLXOpacity.disabled : 1)
                }
            }

            NavigationLink {
                ModelManagerView()
            } label: {
                FLXItem(size: .small) {
                    FLXItemContent {
                        FLXItemTitle("Manage models")
                        FLXItemDescription("Download, verify, activate or delete one model.")
                    }
                    FLXItemActions {
                        Image(systemName: "chevron.right")
                            .flxFont(.footnote)
                            .foregroundStyle(theme.colors.mutedForeground)
                    }
                }
            }
            .buttonStyle(.plain)

            storageRow(
                title: "Audio cache",
                detail: "Synthesised sentences, recreated when you listen.",
                bytes: storage.usage.audioBytes,
                action: "Purge",
                category: .audio
            )

            storageRow(
                title: "Translations",
                detail: "Translated sentences, rebuilt when you read.",
                bytes: storage.usage.translationBytes,
                action: "Purge",
                category: .translations
            )
        }
    }

    private func storageRow(
        title: String,
        detail: String,
        bytes: Int64,
        action: String,
        category: PurgeCategory
    ) -> some View {
        FLXItem(size: .small) {
            FLXItemContent {
                HStack(spacing: FLXSpacing.sm) {
                    FLXItemTitle(title)
                    Spacer(minLength: FLXSpacing.sm)
                    SettingsValue(text: SettingsStorage.formatted(bytes))
                }
                Text(detail)
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
            FLXItemActions {
                Button(action) { pendingPurge = category }
                    .flxFont(.callout, weight: .medium)
                    .foregroundStyle(theme.colors.destructive)
                    .buttonStyle(.plain)
                    .disabled(bytes == 0)
                    .opacity(bytes == 0 ? FLXOpacity.disabled : 1)
            }
        }
    }

    // MARK: - About

    private var about: some View {
        SettingsSection(title: "About", footnote: "Install and refresh steps: docs/08-install-and-refresh.md.") {
            FLXItem(size: .small) {
                HStack(spacing: FLXSpacing.md) {
                    Image("AppMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: theme.radius.md))
                        .accessibilityHidden(true)
                    FLXItemContent {
                        FLXItemTitle("EchoMnema")
                        FLXItemDescription("on-device narration and translation")
                    }
                    SettingsValue(text: version)
                }
            }
            FLXItem(size: .small) {
                FLXItemContent {
                    FLXItemTitle("Signature and refresh")
                    Text(
                        "This build is installed outside the App Store. A free Apple Account normally signs it for 7 days; the profile's own date is in docs/08-install-and-refresh.md. SideStore can refresh that signature on this iPhone through a local VPN; AltStore needs AltServer awake on the same network. If the profile lapses, the app will not launch until it is signed again. Re-signing keeps books, progress, models and caches — the app is re-provisioned, not reinstalled."
                    )
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
                    .id("about-end")
                }
            }
        }
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    /// Screenshot hook: open the screen already scrolled to a named section.
    private func scrollIfRequested(_ proxy: ScrollViewProxy) async {
        #if DEBUG
        guard let target = ProcessInfo.processInfo.environment["ECHOMNEMA_SETTINGS_SCROLL"] else { return }
        try? await Task.sleep(for: .milliseconds(350))
        proxy.scrollTo(target, anchor: .top)
        #endif
    }
}
