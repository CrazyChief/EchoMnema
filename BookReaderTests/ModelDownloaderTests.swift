import CryptoKit
import Foundation
import Network
import SwiftData
import Testing
@testable import BookReader

// MARK: - Helpers

private func manifestURL() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("BookReader/Resources/models.json")
}

private struct TestTimeout: Error {}

private func withTimeout<T: Sendable>(
    _ seconds: Double,
    _ operation: @escaping @Sendable () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: .seconds(seconds))
            throw TestTimeout()
        }
        guard let value = try await group.next() else { throw TestTimeout() }
        group.cancelAll()
        return value
    }
}

private func temporaryFolder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("t032-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func sha256(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

private func samplePayload(_ count: Int) -> Data {
    Data((0..<count).map { UInt8($0 % 251) })
}

private func entry(
    id: String,
    kind: ModelKind,
    url: URL,
    bytes: Int,
    digest: String,
    ramClass: Int = 6
) -> ModelEntry {
    ModelEntry(
        id: id,
        kind: kind,
        displayName: id,
        version: "1",
        url: url,
        bytes: Int64(bytes),
        sha256: digest,
        ramClass: ramClass,
        license: "MIT",
        licenseURL: url,
        files: [ModelFile(path: "model.bin", url: url, bytes: Int64(bytes), sha256: digest)]
    )
}

/// Serves one file over localhost, honours `Range` and can send slowly so a
/// test can interrupt a real `URLSession` download mid-flight.
private final class TestFileServer: @unchecked Sendable {
    private let listener: NWListener
    private let payload: Data
    private let chunkSize: Int
    private let chunkDelay: TimeInterval
    private let queue = DispatchQueue(label: "t032.server")
    private let lock = NSLock()
    private var ranges: [String] = []
    private var connections: [NWConnection] = []
    private(set) var port: UInt16 = 0

    init(payload: Data, chunkSize: Int = 64 * 1024, chunkDelay: TimeInterval = 0) throws {
        self.payload = payload
        self.chunkSize = chunkSize
        self.chunkDelay = chunkDelay
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 5) == .success, let port = listener.port else {
            listener.cancel()
            throw URLError(.cannotConnectToHost)
        }
        self.port = port.rawValue
    }

    var rangeRequests: [String] {
        lock.lock()
        defer { lock.unlock() }
        return ranges
    }

    func close() {
        listener.cancel()
        lock.lock()
        let open = connections
        connections = []
        lock.unlock()
        for connection in open { connection.cancel() }
    }

    private func accept(_ connection: NWConnection) {
        lock.lock()
        connections.append(connection)
        lock.unlock()
        connection.start(queue: queue)
        read(connection, buffer: Data())
    }

    private func read(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let end = buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
                respond(connection, head: head)
            } else if error != nil || isComplete || buffer.count > 1_000_000 {
                connection.cancel()
            } else {
                read(connection, buffer: buffer)
            }
        }
    }

    private func respond(_ connection: NWConnection, head: String) {
        let rangeLine = head
            .split(separator: "\r\n")
            .first { $0.lowercased().hasPrefix("range:") }
        let spec = rangeLine.map { String($0.dropFirst("range:".count)).trimmingCharacters(in: .whitespaces) } ?? ""
        lock.lock()
        ranges.append(spec)
        lock.unlock()
        var start = 0
        if spec.hasPrefix("bytes=") {
            let value = spec.dropFirst("bytes=".count).split(separator: "-").first.map(String.init) ?? ""
            start = max(Int(value) ?? 0, 0)
        }
        let status = start > 0 ? "206 Partial Content" : "200 OK"
        let body = start < payload.count ? payload.subdata(in: start..<payload.count) : Data()
        var headers = "HTTP/1.1 \(status)\r\n"
        headers += "Content-Length: \(body.count)\r\n"
        headers += "Accept-Ranges: bytes\r\n"
        headers += "ETag: \"t032-\(payload.count)\"\r\n"
        headers += "Last-Modified: Wed, 21 Oct 2015 07:28:00 GMT\r\n"
        if start > 0 {
            headers += "Content-Range: bytes \(start)-\(payload.count - 1)/\(payload.count)\r\n"
        }
        headers += "Connection: close\r\n\r\n"
        connection.send(content: Data(headers.utf8), completion: .contentProcessed { [weak self] error in
            guard let self, error == nil else { return }
            send(body, from: 0, on: connection)
        })
    }

    private func send(_ body: Data, from offset: Int, on connection: NWConnection) {
        guard offset < body.count else {
            connection.cancel()
            return
        }
        let end = min(offset + chunkSize, body.count)
        connection.send(content: body.subdata(in: offset..<end), completion: .contentProcessed { [weak self] error in
            guard let self, error == nil else { return }
            if end == body.count {
                connection.cancel()
            } else if chunkDelay > 0 {
                queue.asyncAfter(deadline: .now() + chunkDelay) {
                    self.send(body, from: end, on: connection)
                }
            } else {
                send(body, from: end, on: connection)
            }
        })
    }
}

// MARK: - Manifest facts

@Suite("Model manifest")
struct ModelManifestTests {
    @Test func manifestMatchesHuggingFaceAPI() throws {
        let manifest = try ModelManifest.load(from: manifestURL())
        #expect(Set(manifest.models.map(\.id)) == Set([
            "supertonic-3", "piper-uk-medium", "piper-en-medium", "qwen3-1.7b-iq4xs", "qwen3-0.6b", "gemma-4-e2b-q4km",
        ]))
        let byID = Dictionary(uniqueKeysWithValues: manifest.models.map { ($0.id, $0) })
        #expect(byID["supertonic-3"]?.bytes == 401_276_918)
        #expect(byID["piper-uk-medium"]?.bytes == 76_738_068)
        #expect(byID["piper-en-medium"]?.bytes == 63_207_231)
        #expect(byID["qwen3-1.7b-iq4xs"]?.bytes == 1_010_383_424)
        #expect(byID["qwen3-0.6b"]?.bytes == 396_705_472)
        #expect(byID["gemma-4-e2b-q4km"]?.bytes == 3_427_880_384)
        #expect(byID["gemma-4-e2b-q4km"]?.ramClass == 8)
        #expect(byID["qwen3-1.7b-iq4xs"]?.ramClass == 6)
        #expect(byID["supertonic-3"]?.files.count == 17)
        #expect(byID["qwen3-1.7b-iq4xs"]?.sha256 == "a02e41d3208e97a7cb224297e8d3abb22e5bb8d664362c6be4f48948a3797eec")
        // validate() already proved every top-level byte count equals its files.
    }

    @Test func manifestRejectsASizeDisagreement() throws {
        let file = ModelFile(path: "a.bin", url: URL(string: "https://example.com/a.bin")!, bytes: 10, sha256: String(repeating: "a", count: 64))
        let model = ModelEntry(
            id: "bad", kind: .tts, displayName: "Bad", version: "1",
            url: URL(string: "https://example.com")!, bytes: 11, sha256: file.sha256,
            ramClass: 6, license: "MIT", licenseURL: URL(string: "https://example.com")!, files: [file]
        )
        #expect(throws: ModelManifest.ManifestError.self) {
            try ModelManifest(models: [model]).validate()
        }
    }
}

// MARK: - Downloader

@Suite("Model downloader")
struct ModelDownloaderTests {
    @Test func tamperedFileIsRejectedAndRemoved() async throws {
        let original = samplePayload(64 * 1024)
        let tampered = Data(original.dropLast() + [0xFF])
        let server = try TestFileServer(payload: tampered)
        defer { server.close() }
        let downloader = ModelDownloader()
        defer { downloader.invalidate() }
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = URL(string: "http://127.0.0.1:\(server.port)/model.bin")!
        let model = entry(id: "tampered", kind: .tts, url: url, bytes: original.count, digest: sha256(original))

        var caught: Error?
        do {
            try await withTimeout(15) {
                for try await _ in downloader.download(model, to: folder) {}
            }
        } catch {
            caught = error
        }
        #expect(caught as? ModelDownloadError == ModelDownloadError.checksumMismatch("model.bin"))
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func interruptedDownloadResumesWithRangeRequest() async throws {
        let payload = samplePayload(2 * 1024 * 1024)
        let server = try TestFileServer(payload: payload, chunkSize: 32 * 1024, chunkDelay: 0.02)
        defer { server.close() }
        let downloader = ModelDownloader()
        defer { downloader.invalidate() }
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = URL(string: "http://127.0.0.1:\(server.port)/model.bin")!
        let model = entry(id: "resume", kind: .tts, url: url, bytes: payload.count, digest: sha256(payload))

        let (progress, progressContinuation) = AsyncStream.makeStream(of: Double.self)
        let first = Task {
            do {
                for try await value in downloader.download(model, to: folder) {
                    progressContinuation.yield(value)
                }
            } catch {}
            progressContinuation.finish()
        }
        var iterator = progress.makeAsyncIterator()
        let started = await iterator.next()
        #expect(started != nil && (started ?? 0) > 0)
        first.cancel()
        while await iterator.next() != nil {}
        _ = try? await first.value

        // The resume data is written by the cancellation handler; wait for it.
        let resumeFolder = folder.appendingPathComponent(".resume")
        let deadline = Date.now.addingTimeInterval(5)
        while Date.now < deadline {
            let files = (try? FileManager.default.contentsOfDirectory(atPath: resumeFolder.path)) ?? []
            if !files.isEmpty, server.rangeRequests.contains(where: { !$0.isEmpty }) { break }
            try await Task.sleep(for: .milliseconds(50))
        }

        let finalProgress = try await withTimeout(30) {
            var last: Double = 0
            for try await value in downloader.download(model, to: folder) {
                last = value
            }
            return last
        }
        #expect(finalProgress == 1)
        #expect(server.rangeRequests.contains { $0.hasPrefix("bytes=") })
        let downloaded = try Data(contentsOf: folder.appendingPathComponent("model.bin"))
        #expect(downloaded == payload)
    }
}

// MARK: - Registry

@MainActor
@Suite("Model registry")
struct ModelRegistryTests {
    private func defaults() -> UserDefaults {
        let name = "t032-\(UUID().uuidString)"
        let suite = UserDefaults(suiteName: name)!
        suite.removePersistentDomain(forName: name)
        return suite
    }

    private func registry(
        manifest: ModelManifest,
        context: ModelContext,
        root: URL,
        bytes: UInt64 = 6 * 1_073_741_824,
        defaults: UserDefaults
    ) -> ModelRegistry {
        ModelRegistry(
            manifest: manifest,
            context: context,
            storageRoot: root,
            deviceRAMBytes: bytes,
            defaults: defaults
        )
    }

    @Test func incompatibleModelsAreHiddenUntilShowAll() throws {
        let container = try ModelContainer.app(inMemory: true)
        let manifest = try ModelManifest.load(from: manifestURL())
        let registry = registry(
            manifest: manifest,
            context: ModelContext(container),
            root: try temporaryFolder(),
            defaults: defaults()
        )
        #expect(registry.deviceRAMClass == 6)
        #expect(!registry.visibleRows.contains { $0.id == "gemma-4-e2b-q4km" })
        #expect(registry.visibleRows.allSatisfy { $0.isCompatible })
        registry.showsAll = true
        let gemma = try #require(registry.visibleRows.first { $0.id == "gemma-4-e2b-q4km" })
        #expect(!gemma.isCompatible)
        #expect(gemma.model.ramClass == 8)
    }

    @Test func deletingActiveTTSRequiresAReplacementAndPlaybackAsksToDownload() throws {
        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        let root = try temporaryFolder()
        let defaults = defaults()
        let host = URL(string: "http://127.0.0.1:9/model.bin")!
        let manifest = ModelManifest(models: [
            entry(id: "tts-a", kind: .tts, url: host, bytes: 8, digest: String(repeating: "a", count: 64)),
            entry(id: "tts-b", kind: .tts, url: host, bytes: 8, digest: String(repeating: "b", count: 64)),
        ])
        let a = try #require(manifest.model(id: "tts-a"))
        let installedFolder = root.appendingPathComponent("tts-a/1")
        try FileManager.default.createDirectory(at: installedFolder, withIntermediateDirectories: true)
        context.insert(InstalledModel(
            id: a.id, kind: a.kind.rawValue, version: a.version, localPath: installedFolder.path,
            bytes: a.bytes, sha256: a.sha256, ramClassGB: a.ramClass
        ))
        try context.save()
        defaults.set(a.id, forKey: "models.active.tts")
        let registry = registry(manifest: manifest, context: context, root: root, defaults: defaults)

        #expect(registry.playbackGate(for: .tts) == .ready(a))
        #expect(throws: ModelRegistryError.replacementRequired) {
            try registry.delete(a.id, replacingActiveWith: nil)
        }
        // tts-b is compatible but not installed: deleting a starts its download.
        let b = try #require(manifest.model(id: "tts-b"))
        try registry.delete(a.id, replacingActiveWith: b.id)
        #expect(registry.installedRow(a.id) == nil)
        #expect(registry.playbackGate(for: .tts) == .needsDownload(b))
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("tts-a").path))
        registry.cancelDownload("tts-b")
    }

    @Test func cancellingDownloadDoesNotInstallPartialFiles() async throws {
        let container = try ModelContainer.app(inMemory: true)
        let root = try temporaryFolder()
        let defaults = defaults()
        let payload = samplePayload(1024 * 1024)
        let server = try TestFileServer(payload: payload, chunkSize: 32 * 1024, chunkDelay: 0.02)
        defer { server.close() }
        let url = URL(string: "http://127.0.0.1:\(server.port)/model.bin")!
        let model = entry(id: "slow", kind: .tts, url: url, bytes: payload.count, digest: sha256(payload))
        let registry = registry(
            manifest: ModelManifest(models: [model]),
            context: ModelContext(container),
            root: root,
            defaults: defaults
        )
        registry.startDownload(model.id)
        let start = Date.now.addingTimeInterval(10)
        while Date.now < start {
            if case .downloading(let fraction) = registry.phase(model.id), fraction > 0 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        registry.cancelDownload(model.id)
        try await Task.sleep(for: .seconds(1))
        #expect(registry.installedRow(model.id) == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("slow").path))
        #expect(registry.visibleRows.first?.canResume == true)
    }

    @Test func interruptedDownloadExposesResume() throws {
        let container = try ModelContainer.app(inMemory: true)
        let root = try temporaryFolder()
        let host = URL(string: "http://127.0.0.1:9/model.bin")!
        let model = entry(id: "paused", kind: .tts, url: host, bytes: 8, digest: String(repeating: "a", count: 64))
        let resume = root
            .appendingPathComponent(".staging/paused/1/.resume", isDirectory: true)
        try FileManager.default.createDirectory(at: resume, withIntermediateDirectories: true)
        try Data([0]).write(to: resume.appendingPathComponent("part.data"))
        let registry = registry(
            manifest: ModelManifest(models: [model]),
            context: ModelContext(container),
            root: root,
            defaults: defaults()
        )
        let row = try #require(registry.visibleRows.first)
        #expect(row.phase == .idle)
        #expect(row.canResume)
    }

    @Test func downloadedModelIsInstalledRecordedAndActivated() async throws {
        let container = try ModelContainer.app(inMemory: true)
        let context = ModelContext(container)
        let root = try temporaryFolder()
        let defaults = defaults()
        let payload = samplePayload(32 * 1024)
        let server = try TestFileServer(payload: payload)
        defer { server.close() }
        let url = URL(string: "http://127.0.0.1:\(server.port)/model.bin")!
        let model = entry(id: "small", kind: .tts, url: url, bytes: payload.count, digest: sha256(payload))
        let registry = registry(manifest: ModelManifest(models: [model]), context: context, root: root, defaults: defaults)

        registry.startDownload(model.id)
        let deadline = Date.now.addingTimeInterval(10)
        while registry.installedRow(model.id) == nil, Date.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        let installed = try #require(registry.installedRow(model.id))
        #expect(installed.bytes == Int64(payload.count))
        #expect(installed.sha256 == sha256(payload))
        #expect(installed.localPath == root.appendingPathComponent("small/1").path)
        #expect(defaults.string(forKey: "models.active.tts") == model.id)
        let stored = try Data(contentsOf: URL(fileURLWithPath: installed.localPath).appendingPathComponent("model.bin"))
        #expect(stored == payload)
    }
}
