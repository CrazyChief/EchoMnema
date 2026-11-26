import Foundation
import LlamaSwift
import os

/// What one model load actually cost on this device. `availableBytes` is
/// `os_proc_available_memory()` after the model and context are resident.
struct LlamaLoadReport: Equatable, Sendable {
    let path: String
    let modelBytes: UInt64
    let loadSeconds: Double
    let availableBytesAtLoad: UInt64
}

enum LlamaRunnerError: LocalizedError, Equatable {
    case modelMissing(String)
    case notLoaded
    case modelLoadFailed(String)
    case contextCreationFailed
    case decodeFailed(Int32)
    case tokenizationFailed

    var errorDescription: String? {
        switch self {
        case .modelMissing(let path): "The translation model is missing: \(path)"
        case .notLoaded: "The translation model is not loaded."
        case .modelLoadFailed(let path): "The translation model could not be loaded: \(path)"
        case .contextCreationFailed: "The translation context could not be created."
        case .decodeFailed(let code): "The translation model failed to decode (code \(code))."
        case .tokenizationFailed: "The translation prompt could not be tokenised."
        }
    }
}

/// Thin, streaming wrapper around llama.cpp. One serial queue owns the C
/// pointers; `load`, `generate` and `unload` never run concurrently, and a
/// cancelled stream stops at the next token.
final class LlamaRunner: @unchecked Sendable {
    /// Translation wants room for a chapter's context, not a chatbot session.
    static let defaultContextSize: Int32 = 2_048
    static let defaultBatchSize: Int32 = 512
    static let defaultTemperature: Float = 0.2
    static let defaultTopP: Float = 0.9
    static let defaultMaxTokens = 192

    private let queue = DispatchQueue(label: "com.crazychief.bookreader.llama", qos: .userInitiated)
    private let stateLock = NSLock()

    // Touched only from `queue`, after `load` and before `unload`.
    private var model: OpaquePointer?
    private var context: OpaquePointer?
    private var vocab: OpaquePointer?
    private var contextSize: Int32 = 0
    private var backendInitialized = false

    private var generation: UInt64 = 0
    private var cancelGeneration: UInt64 = 0
    private var stats: LlamaLoadReport?
    private var availableBytesAfterUnload: UInt64?

    var isLoaded: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return model != nil && context != nil
    }

    var lastLoadReport: LlamaLoadReport? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return stats
    }

    var lastUnloadAvailableBytes: UInt64? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return availableBytesAfterUnload
    }

    /// Loads synchronously on the runner's queue and reports the real cost.
    @discardableResult
    func load(path: String, ctx: Int32 = defaultContextSize) async throws -> LlamaLoadReport {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LlamaLoadReport, Error>) in
            queue.async { [self] in
                do {
                    continuation.resume(returning: try loadOnQueue(path: path, ctx: ctx))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Tokens arrive as soon as llama.cpp emits them; the consumer can show
    /// progress before the full translation exists.
    func generate(
        prompt: String,
        maxTokens: Int = defaultMaxTokens,
        temperature: Float = defaultTemperature
    ) throws -> AsyncStream<String> {
        guard isLoaded else { throw LlamaRunnerError.notLoaded }

        stateLock.lock()
        generation &+= 1
        let id = generation
        stateLock.unlock()

        return AsyncStream { continuation in
            continuation.onTermination = { [weak self] _ in
                self?.cancel(id)
            }
            queue.async { [self] in
                generateOnQueue(prompt: prompt, maxTokens: maxTokens, temperature: temperature, id: id, continuation: continuation)
            }
        }
    }

    /// Frees the model and context and returns the memory the process got back.
    @discardableResult
    func unload() -> UInt64? {
        stateLock.lock()
        cancelGeneration = generation
        stateLock.unlock()

        queue.sync { [self] in
            unloadOnQueue()
        }

        stateLock.lock()
        defer { stateLock.unlock() }
        return availableBytesAfterUnload
    }

    // MARK: - Queue-confined work

    private func loadOnQueue(path: String, ctx: Int32) throws -> LlamaLoadReport {
        unloadOnQueue()

        guard FileManager.default.fileExists(atPath: path) else {
            throw LlamaRunnerError.modelMissing(path)
        }
        let started = CFAbsoluteTimeGetCurrent()

        if !backendInitialized {
            llama_backend_init()
            backendInitialized = true
        }

        var modelParams = llama_model_default_params()
        modelParams.n_gpu_layers = Self.gpuLayers
        modelParams.load_mode = LLAMA_LOAD_MODE_MMAP
        guard let loadedModel = llama_model_load_from_file(path, modelParams) else {
            throw LlamaRunnerError.modelLoadFailed(path)
        }

        var contextParams = llama_context_default_params()
        contextParams.n_ctx = UInt32(ctx)
        contextParams.n_batch = UInt32(Self.defaultBatchSize)
        contextParams.n_ubatch = UInt32(Self.defaultBatchSize)
        let threads = Int32(max(2, ProcessInfo.processInfo.activeProcessorCount - 1))
        contextParams.n_threads = threads
        contextParams.n_threads_batch = threads
        guard let loadedContext = llama_init_from_model(loadedModel, contextParams) else {
            llama_model_free(loadedModel)
            throw LlamaRunnerError.contextCreationFailed
        }

        model = loadedModel
        context = loadedContext
        vocab = llama_model_get_vocab(loadedModel)
        contextSize = ctx

        let attributes = try? FileManager.default.attributesOfItem(atPath: path)
        let bytes = (attributes?[.size] as? NSNumber)?.uint64Value ?? 0
        let report = LlamaLoadReport(
            path: path,
            modelBytes: bytes,
            loadSeconds: CFAbsoluteTimeGetCurrent() - started,
            availableBytesAtLoad: Self.availableMemory()
        )

        stateLock.lock()
        stats = report
        availableBytesAfterUnload = nil
        stateLock.unlock()

        print(
            "T040 load=\(String(format: "%.3f", report.loadSeconds))s "
                + "model=\(bytes) available=\(report.availableBytesAtLoad)"
        )
        return report
    }

    private func generateOnQueue(
        prompt: String,
        maxTokens: Int,
        temperature: Float,
        id: UInt64,
        continuation: AsyncStream<String>.Continuation
    ) {
        stateLock.lock()
        let shouldStop = cancelGeneration == id
        stateLock.unlock()
        guard !shouldStop, let context, let vocab else {
            continuation.finish()
            return
        }

        // Each sentence is a fresh translation; the context is reused, so the
        // KV cache must start at position 0 again.
        llama_memory_clear(llama_get_memory(context), true)

        let promptTokens: [llama_token]
        do {
            promptTokens = try Self.tokenize(prompt, vocab: vocab)
        } catch {
            continuation.finish()
            return
        }
        guard !promptTokens.isEmpty else {
            continuation.finish()
            return
        }

        var batch = llama_batch_init(Self.defaultBatchSize, 0, 1)
        defer { llama_batch_free(batch) }

        do {
            try Self.decodePrompt(promptTokens, context: context, batch: &batch, contextSize: contextSize)
        } catch {
            continuation.finish()
            return
        }

        var samplerParams = llama_sampler_chain_default_params()
        samplerParams.no_perf = true
        let chain = llama_sampler_chain_init(samplerParams)
        defer { llama_sampler_free(chain) }
        llama_sampler_chain_add(chain, llama_sampler_init_top_k(40))
        llama_sampler_chain_add(chain, llama_sampler_init_top_p(Self.defaultTopP, 1))
        llama_sampler_chain_add(chain, llama_sampler_init_temp(temperature))
        llama_sampler_chain_add(chain, llama_sampler_init_dist(42))

        let limit = max(0, min(maxTokens, Int(contextSize) - promptTokens.count - 1))
        var decoder = UTF8StreamDecoder()
        var position = Int32(promptTokens.count)

        for _ in 0..<limit {
            stateLock.lock()
            let cancelled = cancelGeneration == id
            stateLock.unlock()
            if cancelled || Task.isCancelled { break }

            let token = llama_sampler_sample(chain, context, -1)
            if llama_vocab_is_eog(vocab, token) { break }
            llama_sampler_accept(chain, token)

            if let piece = Self.piece(for: token, vocab: vocab), let text = decoder.consume(piece), !text.isEmpty {
                continuation.yield(text)
            }

            Self.prepare(&batch, token: token, position: position)
            position += 1
            if llama_decode(context, batch) != 0 { break }
        }

        if let tail = decoder.flush(), !tail.isEmpty {
            continuation.yield(tail)
        }
        continuation.finish()
    }

    private func unloadOnQueue() {
        if let context {
            llama_free(context)
        }
        if let model {
            llama_model_free(model)
        }
        context = nil
        model = nil
        vocab = nil
        contextSize = 0
        if backendInitialized {
            llama_backend_free()
            backendInitialized = false
        }

        let available = Self.availableMemory()
        stateLock.lock()
        availableBytesAfterUnload = available
        stateLock.unlock()
        print("T040 unload available=\(available)")
    }

    // MARK: - C helpers

    private static var gpuLayers: Int32 {
        // The Metal backend compiles its kernel library on first load (~10 s
        // on an A15), which breaks the cold-load budget. CPU decoding keeps
        // the load under 6 s and is fast enough for sentence-sized prompts.
        0
    }

    private static func availableMemory() -> UInt64 {
        #if os(iOS)
        UInt64(os_proc_available_memory())
        #else
        0
        #endif
    }

    private func cancel(_ id: UInt64) {
        stateLock.lock()
        if generation == id {
            cancelGeneration = id
        }
        stateLock.unlock()
    }

    private static func tokenize(_ text: String, vocab: OpaquePointer) throws -> [llama_token] {
        let byteCount = Int32(text.utf8.count)
        var tokens = [llama_token](repeating: 0, count: Int(byteCount) + 2)
        var count = llama_tokenize(vocab, text, byteCount, &tokens, Int32(tokens.count), true, true)
        if count < 0 {
            tokens = [llama_token](repeating: 0, count: Int(-count))
            count = llama_tokenize(vocab, text, byteCount, &tokens, Int32(tokens.count), true, true)
        }
        guard count > 0 else { throw LlamaRunnerError.tokenizationFailed }
        return Array(tokens.prefix(Int(count)))
    }

    private static func decodePrompt(
        _ tokens: [llama_token],
        context: OpaquePointer,
        batch: inout llama_batch,
        contextSize: Int32
    ) throws {
        guard tokens.count < Int(contextSize) else { throw LlamaRunnerError.decodeFailed(-1) }
        var offset = 0
        while offset < tokens.count {
            let count = min(Int(defaultBatchSize), tokens.count - offset)
            batch.n_tokens = Int32(count)
            for index in 0..<count {
                let destination = offset + index
                batch.token![index] = tokens[destination]
                batch.pos![index] = Int32(destination)
                batch.n_seq_id![index] = 1
                batch.seq_id![index]![0] = 0
                batch.logits![index] = destination == tokens.count - 1 ? 1 : 0
            }
            let result = llama_decode(context, batch)
            guard result == 0 else { throw LlamaRunnerError.decodeFailed(result) }
            offset += count
        }
    }

    private static func prepare(_ batch: inout llama_batch, token: llama_token, position: Int32) {
        batch.n_tokens = 1
        batch.token![0] = token
        batch.pos![0] = position
        batch.n_seq_id![0] = 1
        batch.seq_id![0]![0] = 0
        batch.logits![0] = 1
    }

    /// A token may split a multi-byte UTF-8 character; hold the incomplete
    /// tail until the next token completes it.
    private static func piece(for token: llama_token, vocab: OpaquePointer) -> [UInt8]? {
        var buffer = [CChar](repeating: 0, count: 32)
        var length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        if length < 0 {
            buffer = [CChar](repeating: 0, count: Int(-length))
            length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, false)
        }
        guard length > 0 else { return nil }
        return buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }
    }
}

private struct UTF8StreamDecoder {
    private var pending: [UInt8] = []

    mutating func consume(_ bytes: [UInt8]) -> String? {
        pending.append(contentsOf: bytes)
        guard let end = validPrefixEnd() else { return nil }
        let text = String(decoding: pending[..<end], as: UTF8.self)
        pending.removeFirst(end)
        return text
    }

    mutating func flush() -> String? {
        guard !pending.isEmpty else { return nil }
        let text = String(decoding: pending, as: UTF8.self)
        pending.removeAll(keepingCapacity: false)
        return text
    }

    private func validPrefixEnd() -> Int? {
        for end in stride(from: pending.count, through: 1, by: -1) {
            if String(bytes: pending[..<end], encoding: .utf8) != nil {
                return end
            }
        }
        return nil
    }
}
