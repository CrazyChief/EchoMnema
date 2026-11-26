import Foundation
import SwiftUI
import Translation

/// On-device translator backed by Apple's Translation framework.
///
/// A `TranslationSession` only exists for the lifetime of a `.translationTask`
/// action, so this engine queues batches and lets the host view hand the
/// session in (`View.appleTranslationHost`). One session translates every
/// sentence of a batch; responses are re-ordered by `clientIdentifier`.
@available(iOS 18.0, *)
@MainActor
final class AppleTranslationEngine: ObservableObject, TranslationEngine {
    nonisolated static var engineID: String { "apple" }
    /// The framework takes no context or free-form instructions.
    nonisolated static var maxContextSentences: Int { 0 }

    /// The framework exposes no granular download progress, only "started"
    /// and "finished"; the UI should treat this as indeterminate.
    var onDownloadProgress: ((Double) -> Void)?

    /// Drives `.translationTask`; nil means no host is needed right now.
    @Published private(set) var configuration: TranslationSession.Configuration?
    /// Result of the launch-time probe, for diagnostics and the settings screen.
    private(set) var startupStatus: LanguageAvailability.Status?

    private final class PendingBatch {
        let source: Locale.Language
        let target: Locale.Language
        let requests: [TranslationSession.Request]
        let needsDownload: Bool
        var continuation: CheckedContinuation<[String], Error>?
        var isCancelled = false

        init(
            source: Locale.Language,
            target: Locale.Language,
            requests: [TranslationSession.Request],
            needsDownload: Bool
        ) {
            self.source = source
            self.target = target
            self.requests = requests
            self.needsDownload = needsDownload
        }

        func resume(_ result: Result<[String], Error>) {
            guard let continuation else { return }
            self.continuation = nil
            continuation.resume(with: result)
        }
    }

    private var pending: [PendingBatch] = []
    private var isHosting = false
    private var hostedSource: Locale.Language?
    private var hostedTarget: Locale.Language?

    init(sourceLanguage: String = "uk", targetLanguage: String = "en") {
        Task { [weak self] in
            let status = await Self.availability(source: sourceLanguage, target: targetLanguage)
            guard let self else { return }
            startupStatus = status
            print("T039 apple \(sourceLanguage)->\(targetLanguage) startup=\(status)")
        }
    }

    nonisolated static func availability(
        source: String,
        target: String
    ) async -> LanguageAvailability.Status {
        await LanguageAvailability().status(
            from: Locale.Language(identifier: source),
            to: Locale.Language(identifier: target)
        )
    }

    func translate(_ sentences: [Sentence], context: TranslationContext) async throws -> [String] {
        guard !sentences.isEmpty else { return [] }

        let source = Locale.Language(identifier: context.sourceLanguage)
        let target = Locale.Language(identifier: context.targetLanguage)
        let status = await Self.availability(
            source: context.sourceLanguage,
            target: context.targetLanguage
        )
        switch status {
        case .installed, .supported:
            break
        case .unsupported:
            throw TranslationEngineError.unsupportedPair(
                source: context.sourceLanguage,
                target: context.targetLanguage
            )
        @unknown default:
            throw TranslationEngineError.unsupportedPair(
                source: context.sourceLanguage,
                target: context.targetLanguage
            )
        }

        let requests = sentences.enumerated().map {
            TranslationSession.Request(sourceText: $0.element.text, clientIdentifier: String($0.offset))
        }
        let batch = PendingBatch(
            source: source,
            target: target,
            requests: requests,
            needsDownload: status == .supported
        )
        pending.append(batch)
        startHost(for: batch)

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                batch.continuation = continuation
                if batch.isCancelled {
                    batch.resume(.failure(CancellationError()))
                }
            }
        } onCancel: {
            Task { @MainActor in
                batch.isCancelled = true
                self.pending.removeAll { $0 === batch }
                batch.resume(.failure(CancellationError()))
                if self.pending.isEmpty { self.configuration = nil }
            }
        }
    }

    /// Called from `.translationTask`; stays alive until the queue is drained
    /// so the system keeps the session valid.
    func run(_ session: TranslationSession) async {
        while let batch = pending.first {
            if batch.isCancelled {
                pending.removeFirst()
                batch.resume(.failure(CancellationError()))
                continue
            }
            guard batch.source == hostedSource, batch.target == hostedTarget else { break }
            pending.removeFirst()

            do {
                if batch.needsDownload {
                    onDownloadProgress?(0)
                    try await session.prepareTranslation()
                    onDownloadProgress?(1)
                }
                let responses = try await session.translations(from: batch.requests)
                if batch.isCancelled { throw CancellationError() }
                batch.resume(.success(Self.orderedTexts(responses, count: batch.requests.count)))
            } catch {
                batch.resume(.failure(batch.isCancelled ? CancellationError() : error))
            }
        }

        isHosting = false
        configuration = nil
        if let next = pending.first { startHost(for: next) }
    }

    private func startHost(for batch: PendingBatch) {
        guard !isHosting else { return }
        isHosting = true
        hostedSource = batch.source
        hostedTarget = batch.target
        var configuration = TranslationSession.Configuration(
            source: batch.source,
            target: batch.target
        )
        // A fresh version makes SwiftUI start a new task for the next batch.
        configuration.invalidate()
        self.configuration = configuration
    }

    /// Responses can arrive in any order; the protocol promises request order.
    nonisolated static func orderedTexts(
        _ responses: [TranslationSession.Response],
        count: Int
    ) -> [String] {
        var ordered = [String?](repeating: nil, count: count)
        var unexpected: [String] = []
        for response in responses {
            if let raw = response.clientIdentifier,
               let index = Int(raw),
               ordered.indices.contains(index),
               ordered[index] == nil {
                ordered[index] = response.targetText
            } else {
                unexpected.append(response.targetText)
            }
        }
        for index in ordered.indices where ordered[index] == nil {
            ordered[index] = unexpected.isEmpty ? "" : unexpected.removeFirst()
        }
        return ordered.map { $0 ?? "" }
    }
}

@available(iOS 18.0, *)
extension View {
    /// Hosts the engine's next session. Apply once, above any view that calls
    /// `translate`.
    func appleTranslationHost(_ engine: AppleTranslationEngine) -> some View {
        translationTask(engine.configuration) { session in
            await engine.run(session)
        }
    }
}

#if DEBUG
/// Device harness for the first-use download (`BOOKREADER_TRANSLATION_DEMO=fr`).
@available(iOS 18.0, *)
struct AppleTranslationDemoView: View {
    @StateObject private var engine = AppleTranslationEngine()
    @State private var outcome = "T039 WAITING"

    var body: some View {
        Text(outcome)
            .font(.body)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.opacity(0.9))
            .foregroundStyle(Color.white)
            .appleTranslationHost(engine)
            .task {
                let target = ProcessInfo.processInfo.environment["BOOKREADER_TRANSLATION_DEMO"] ?? "fr"
                let sentence = Sentence(
                    id: SentenceID(bookID: UUID(), chapter: 0, index: 0),
                    text: "The forest is silent."
                )
                do {
                    let result = try await engine.translate(
                        [sentence],
                        context: TranslationContext(sourceLanguage: "en", targetLanguage: target)
                    )
                    outcome = "T039 RESULT \(result.joined(separator: " | "))"
                } catch {
                    outcome = "T039 ERROR \(error.localizedDescription)"
                }
            }
    }
}
#endif
