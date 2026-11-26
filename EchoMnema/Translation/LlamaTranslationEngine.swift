import Foundation
import SwiftUI

enum LlamaTranslationError: LocalizedError, Equatable {
    case emptyResponse(String)

    var errorDescription: String? {
        switch self {
        case .emptyResponse(let model):
            "\(model) returned an empty translation."
        }
    }
}

/// Qwen3 GGUF translation through `LlamaRunner`. One prompt per sentence with
/// shared context (T042); the model's answer is the first non-empty line.
final class LlamaTranslationEngine: TranslationEngine, @unchecked Sendable {
    nonisolated static let engineID = "qwen3"
    /// The prompt builder may carry the previous three source sentences.
    nonisolated static let maxContextSentences = TranslationPrompt.maxContextSentences

    let model: ModelEntry
    let installed: InstalledModel
    private let runner: LlamaRunner
    private var memoryWarningToken: NSObjectProtocol?

    init(model: ModelEntry, installed: InstalledModel, runner: LlamaRunner = LlamaRunner()) {
        self.model = model
        self.installed = installed
        self.runner = runner
        // The language model is the largest thing this process holds; a memory
        // warning must free it before the OS kills the app. `translate` reloads
        // lazily, so narration continues after the warning instead of failing.
        // Off the posting thread: `unload` drains the runner's serial queue.
        memoryWarningToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            DispatchQueue.global(qos: .userInitiated).async {
                self?.unload()
            }
        }
    }

    deinit {
        if let token = memoryWarningToken {
            NotificationCenter.default.removeObserver(token)
        }
    }

    var isLoaded: Bool { runner.isLoaded }
    var lastLoadReport: LlamaLoadReport? { runner.lastLoadReport }
    var lastUnloadAvailableBytes: UInt64? { runner.lastUnloadAvailableBytes }

    @discardableResult
    func load() async throws -> LlamaLoadReport {
        try await runner.load(path: Self.modelPath(model: model, installed: installed).path)
    }

    func unload() {
        runner.unload()
    }

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        guard !sentences.isEmpty else { return [] }
        if !runner.isLoaded {
            try await load()
        }

        var translations: [String] = []
        translations.reserveCapacity(sentences.count)
        for (index, sentence) in sentences.enumerated() {
            if Task.isCancelled { throw CancellationError() }
            let stream = try stream(sentence: sentence.text, context: context)
            var raw = ""
            for await token in stream {
                raw += token
            }
            if Task.isCancelled { throw CancellationError() }
            let answer = Self.parse(raw, source: sentence.text)
            guard !answer.isEmpty else {
                throw LlamaTranslationError.emptyResponse(model.displayName)
            }
            print("T040 translated \(index + 1)/\(sentences.count) chars=\(answer.count)")
            translations.append(answer)
        }
        return translations
    }

    /// Raw token stream for one sentence, so a view can render progress.
    func stream(sentence: String, context: TranslationContext) throws -> AsyncStream<String> {
        try runner.generate(prompt: Self.prompt(for: sentence, context: context))
    }

    // MARK: - RAM tier

    /// `docs/00-analysis.md` §2.3b, T040 and T046: the 1.7B tier needs 6 GB (T046
    /// measured a 1 286 MB peak with 2 878 MB free at load on the 6 GB iPhone 14)
    /// and a Piper narrator, never alongside Supertonic.
    nonisolated static func recommendedModelID(
        deviceRAMBytes: UInt64,
        activeTTSModelID: String?
    ) -> String {
        let ramClass = ModelRegistry.ramClass(for: deviceRAMBytes)
        if ramClass >= 6, activeTTSModelID != "supertonic-3" {
            return "qwen3-1.7b-iq4xs"
        }
        return "qwen3-0.6b"
    }

    nonisolated static func recommendedModel(
        in manifest: ModelManifest,
        deviceRAMBytes: UInt64,
        activeTTSModelID: String?
    ) -> ModelEntry? {
        manifest.model(
            id: recommendedModelID(
                deviceRAMBytes: deviceRAMBytes,
                activeTTSModelID: activeTTSModelID
            )
        )
    }

    // MARK: - Prompt

    /// The single prompt builder (`TranslationPrompt.swift`).
    nonisolated static func prompt(for sentence: String, context: TranslationContext) -> String {
        TranslationPrompt.build(context: context, sentence: sentence, engineID: engineID)
    }

    /// Cache identity for the editable prompt settings (T043).
    nonisolated static func promptHash(for context: TranslationContext) -> String {
        TranslationPrompt.promptHash(engineID: engineID, context: context)
    }

    /// Strips a chat-template tail, role labels and an echoed source line;
    /// the answer is the first remaining non-empty line.
    nonisolated static func parse(_ raw: String, source: String) -> String {
        var text = raw
        if let end = text.range(of: "<|im_end|>") {
            text = String(text[..<end.lowerBound])
        }
        text = text.replacingOccurrences(of: "<|im_start|>", with: "\n")
        if let thinkEnd = text.range(of: "</think>") {
            text = String(text[thinkEnd.upperBound...])
        }

        let sourceLine = clean(source)
        var lines = text
            .components(separatedBy: .newlines)
            .map(clean)
            .filter { !$0.isEmpty }

        let labels = ["translation:", "english:", "output:", "translation "]
        while let first = lines.first {
            let lowered = first.lowercased()
            if let label = labels.first(where: { lowered.hasPrefix($0) }) {
                let stripped = String(first.dropFirst(label.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if stripped.isEmpty {
                    lines.removeFirst()
                } else {
                    lines[0] = stripped
                    break
                }
            } else if lowered.hasPrefix("assistant") || lowered == "sure" || first == sourceLine
                || lowered == "<think>" || lowered == "thinking" {
                lines.removeFirst()
            } else {
                break
            }
        }

        guard var answer = lines.first else { return "" }
        answer = stripNumbering(answer)
        return clean(answer)
    }

    private nonisolated static func clean(_ line: String) -> String {
        var value = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let wrappers: [(Character, Character)] = [("\"", "\""), ("«", "»"), ("“", "”"), ("'", "'")]
        for (leading, trailing) in wrappers {
            if value.first == leading, value.last == trailing, value.count > 1 {
                value.removeFirst()
                value.removeLast()
                value = value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return value
    }

    private nonisolated static func stripNumbering(_ line: String) -> String {
        guard let dot = line.firstIndex(of: ".") else { return line }
        let number = line[..<dot]
        guard !number.isEmpty, number.allSatisfy(\.isNumber) else { return line }
        return String(line[line.index(after: dot)...]).trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Installed files

    nonisolated static func modelPath(model: ModelEntry, installed: InstalledModel) -> URL {
        let file = model.files.first { $0.path.lowercased().hasSuffix(".gguf") } ?? model.files[0]
        return URL(fileURLWithPath: installed.localPath, isDirectory: true)
            .appendingPathComponent(file.path)
    }

    /// Finds an installed GGUF without needing a SwiftData row; used by the
    /// device harness and a future cold start.
    nonisolated static func installedModelPath(
        modelID: String,
        storageRoot: URL = ModelRegistry.defaultStorageRoot
    ) -> URL? {
        let folder = storageRoot.appendingPathComponent(modelID, isDirectory: true)
        guard let walker = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: nil
        ) else { return nil }
        for case let url as URL in walker where url.pathExtension.lowercased() == "gguf" {
            return url
        }
        return nil
    }
}

#if DEBUG
/// Device harness for T040 (`BOOKREADER_LLAMA_DEMO=1`). It renders each token
/// as it streams, so a frozen screen is visible as a bug.
struct LlamaTranslationDemoView: View {
    @Environment(\.flxTheme) private var theme
    @State private var status = "T040 locating model…"
    @State private var lines: [String] = []
    @State private var current = ""
    @State private var progress = 0.0

    private let sentences = LlamaDemoPassage.sentences

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.md) {
                Text(status)
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
                FLXProgressView(value: progress)
                if !current.isEmpty {
                    Text(current)
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.foreground)
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.foreground)
                }
            }
            .padding(FLXSpacing.lg)
        }
        .background(theme.colors.background)
        .task { await run() }
    }

    @MainActor
    private func run() async {
        let storageRoot = ModelRegistry.defaultStorageRoot
        guard let path = LlamaTranslationEngine.installedModelPath(
            modelID: "qwen3-1.7b-iq4xs",
            storageRoot: storageRoot
        ) else {
            status = "T040 missing qwen3-1.7b-iq4xs under \(storageRoot.path)"
            return
        }

        let runner = LlamaRunner()
        do {
            let report = try await runner.load(path: path.path)
            let available = report.availableBytesAtLoad
            status = available == 0
                ? "T040 loaded in \(String(format: "%.2f", report.loadSeconds)) s"
                : "T040 loaded in \(String(format: "%.2f", report.loadSeconds)) s, available \(available)"
            let context = TranslationContext(
                sourceLanguage: "uk",
                targetLanguage: "en",
                chapterTitle: "Демо",
                bookTitle: "Тіні забутих предків"
            )
            for (index, sentence) in sentences.enumerated() {
                current = ""
                status = "T040 translating \(index + 1)/\(sentences.count)"
                let prompt = LlamaTranslationEngine.prompt(for: sentence, context: context)
                let stream = try runner.generate(prompt: prompt)
                for try await token in stream {
                    current += token
                    progress = (Double(index) + 0.5) / Double(sentences.count)
                }
                lines.append("\(index + 1). \(LlamaTranslationEngine.parse(current, source: sentence))")
                progress = Double(index + 1) / Double(sentences.count)
                status = "T040 streaming \(index + 1)/\(sentences.count)"
            }
            _ = runner.unload()
            status = "T040 done; available after unload \(runner.lastUnloadAvailableBytes ?? 0)"
        } catch {
            status = "T040 error: \(error.localizedDescription)"
        }
        current = ""
    }
}

enum LlamaDemoPassage {
    static let sentences: [String] = [
        "Ліс мовчить, і тільки вітер гойдає верхівки старих смерек.",
        "Іван ішов стежкою, яка вела до річки.",
        "Він згадав, як батько вчив його слухати тишу.",
        "Над горами повільно пливли сиві хмари.",
        "Марічка чекала біля старої криниці.",
        "Її руки були холодні від ранкової води.",
        "Вони разом дивилися, як сонце піднімається над полониною.",
        "У селі ще спали, і дим із коминів стояв нерухомо.",
        "Птахи прокидалися в кущах і починали свою пісню.",
        "Іван розповів їй про далеку дорогу, яку бачив уві сні.",
        "Вона слухала мовчки, не перебиваючи його.",
        "Кожне слово падало в тишу, наче камінь у воду.",
        "Раптом із лісу долинув далекий звук трембіти.",
        "Марічка здригнулася і мимоволі взяла його за руку.",
        "Вони стояли так, доки звук не розчинився в повітрі.",
        "Сонце вже золотило верхівки дерев.",
        "Пора було повертатися до села.",
        "Дорога назад здавалася коротшою, ніж учора.",
        "Біля воріт їх зустрів старий пес.",
        "Так почався день, який вони запам'ятали назавжди."
    ]
}
#endif
