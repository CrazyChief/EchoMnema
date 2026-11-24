import SwiftData
import SwiftUI

/// Global translation defaults. A book's own value wins; a missing value falls
/// back here, so the same screen changes what the next book opens with.
enum TranslationDefaults {
    static let engineKey = "translation.default.engine"
    static let targetKey = "translation.default.target"
    static let promptKey = "translation.default.prompt"
    static let automatic = "auto"
    static let off = "off"

    struct EngineOption: Identifiable, Equatable {
        let id: String
        let name: String
    }

    static let engines: [EngineOption] = [
        EngineOption(id: off, name: "Off"),
        EngineOption(id: "apple", name: "Apple Translation"),
        EngineOption(id: "qwen3-1.7b-iq4xs", name: "Qwen3 1.7B"),
        EngineOption(id: "qwen3-0.6b", name: "Qwen3 0.6B"),
        EngineOption(id: "gemma-4-e2b-q4km", name: "Gemma 4 E2B"),
    ]

    static let targetIDs = [automatic, "en", "uk"]

    static func globalEngine(_ defaults: UserDefaults = .standard) -> String? {
        let raw = defaults.string(forKey: engineKey) ?? off
        return TranslationEngineSupport.isEnabled(raw) ? raw : nil
    }

    static func effectiveEngine(
        _ settings: BookSettings?,
        defaults: UserDefaults = .standard
    ) -> String? {
        if let stored = settings?.translationEngine {
            return TranslationEngineSupport.isEnabled(stored) ? stored : nil
        }
        return globalEngine(defaults)
    }

    static func resolvedTarget(
        _ stored: String?,
        sourceLanguage: String,
        options: [String],
        defaults: UserDefaults = .standard
    ) -> String {
        if let stored, options.contains(stored) { return stored }
        let global = defaults.string(forKey: targetKey) ?? automatic
        if global != automatic, options.contains(global) { return global }
        return options.first ?? "en"
    }

    static func effectivePrompt(
        _ settings: BookSettings?,
        defaults: UserDefaults = .standard
    ) -> String {
        settings?.extraPrompt ?? defaults.string(forKey: promptKey) ?? ""
    }

    static func engineName(_ id: String) -> String {
        engines.first { $0.id == id }?.name ?? id
    }

    static func targetName(_ id: String) -> String {
        id == automatic ? "Automatic" : TranslationTargets.name(id)
    }
}

enum NarrationModelName {
    static func name(_ id: String) -> String {
        switch id {
        case "supertonic-3": "Supertonic 3"
        case "piper-uk-medium": "Piper Ukrainian"
        case "piper-en-medium": "Piper English"
        default: id
        }
    }
}

/// Preset voices only (T051 decision): no custom voice or voice-management row.
enum NarrationVoiceCatalog {
    static func voices(modelID: String) -> [Voice] {
        if modelID.hasPrefix("supertonic") {
            return SupertonicEngine.catalog()
        }
        if modelID.hasPrefix("piper") {
            return PiperEngine.catalog()
        }
        return []
    }
}

enum PurgeCategory: String, Identifiable {
    case audio
    case translations
    case models

    var id: String { rawValue }

    var title: String {
        switch self {
        case .audio: "Purge audio cache?"
        case .translations: "Purge translations?"
        case .models: "Delete all models?"
        }
    }

    var message: String {
        switch self {
        case .audio:
            "Sentences are re-synthesised as you listen. Books, highlights and reading progress stay."
        case .translations:
            "Translations are rebuilt on demand. Books, highlights and reading progress stay."
        case .models:
            "Playback keeps using a model already in memory; the next session must download one again. Books and progress stay."
        }
    }

    var action: String {
        switch self {
        case .audio: "Purge audio"
        case .translations: "Purge translations"
        case .models: "Delete all models"
        }
    }
}

/// File-system truth for the storage rows. T052 replaces this walk with the
/// bounded `StorageManager`; until then the screen reports allocated bytes and
/// purges the same folders the caches own.
@MainActor
@Observable
final class SettingsStorage {
    struct Usage: Equatable {
        var audioBytes: Int64 = 0
        var translationBytes: Int64 = 0
        var modelBytes: Int64 = 0
    }

    var usage = Usage()

    private let audioRoot: URL
    private let translationRoot: URL
    private let modelRoot: URL
    private let defaults: UserDefaults

    init(
        audioRoot: URL = AudioCache.defaultRoot,
        translationRoot: URL = TranslationCache.defaultRoot,
        modelRoot: URL = ModelRegistry.defaultStorageRoot,
        defaults: UserDefaults = .standard
    ) {
        self.audioRoot = audioRoot
        self.translationRoot = translationRoot
        self.modelRoot = modelRoot
        self.defaults = defaults
    }

    func refresh() async {
        let audio = audioRoot
        let translations = translationRoot
        let models = modelRoot
        let sizes = await Task.detached(priority: .utility) {
            Usage(
                audioBytes: Self.allocatedBytes(in: audio),
                translationBytes: Self.allocatedBytes(in: translations),
                modelBytes: Self.allocatedBytes(in: models)
            )
        }.value
        usage = sizes
    }

    func purge(_ category: PurgeCategory, context: ModelContext) async {
        switch category {
        case .audio:
            await AudioCache(root: audioRoot).purgeAll()
        case .translations:
            await TranslationCache(root: translationRoot).purgeAll()
        case .models:
            let rows = (try? context.fetch(FetchDescriptor<InstalledModel>())) ?? []
            for row in rows { context.delete(row) }
            try? context.save()
            try? FileManager.default.removeItem(at: modelRoot)
            for kind in ModelKind.allCases {
                defaults.removeObject(forKey: "models.active.\(kind.rawValue)")
            }
        }
        await refresh()
    }

    nonisolated static func allocatedBytes(in root: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey]
        guard let files = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys
        ) else { return 0 }

        var total: Int64 = 0
        for case let url as URL in files {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            total += Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        return total
    }

    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

struct SettingsSection<Content: View>: View {
    @Environment(\.flxTheme) private var theme

    let title: String
    let footnote: String?
    let content: Content

    init(title: String, footnote: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footnote = footnote
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Text(title)
                .flxFont(.headline)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)
            FLXCard {
                VStack(spacing: FLXSpacing.none) {
                    content
                }
            }
            if let footnote {
                Text(footnote)
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// One settings row: title on the left, value or action on the right.
struct SettingsRow<Trailing: View>: View {
    @Environment(\.flxTheme) private var theme

    let title: String
    let detail: String?
    let trailing: Trailing

    init(title: String, detail: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.detail = detail
        self.trailing = trailing()
    }

    var body: some View {
        FLXItem(size: .small) {
            FLXItemContent {
                FLXItemTitle(title)
                if let detail {
                    FLXItemDescription(detail)
                }
            }
            FLXItemActions {
                trailing
            }
        }
    }
}

struct SettingsValue: View {
    @Environment(\.flxTheme) private var theme

    let text: String

    var body: some View {
        Text(text)
            .flxFont(.body)
            .foregroundStyle(theme.colors.mutedForeground)
            .multilineTextAlignment(.trailing)
    }
}
