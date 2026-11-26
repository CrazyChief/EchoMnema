import CryptoKit
import Foundation

enum ModelDownloadError: LocalizedError, Equatable {
    case badStatus(Int)
    case checksumMismatch(String)
    case incompleteDownload

    var errorDescription: String? {
        switch self {
        case .badStatus(let code):
            "The download server answered with HTTP \(code). Try again."
        case .checksumMismatch(let path):
            "The model file failed verification (\(path)). It was removed; download it again."
        case .incompleteDownload:
            "The model download did not finish. Resume it to continue."
        }
    }
}

/// Downloads one model's files with `URLSession` download tasks. Progress is an
/// `AsyncThrowingStream` of 0…1; cancelling the consuming task cancels the
/// underlying task and keeps its resume data under the staging folder, so the
/// next attempt continues where it stopped instead of starting over.
final class ModelDownloader: NSObject, @unchecked Sendable {
    private final class Job: @unchecked Sendable {
        let destination: URL
        let resumeURL: URL
        let expectedBytes: Int64
        let onProgress: @Sendable (Int64) -> Void
        private let lock = NSLock()
        private var continuation: CheckedContinuation<Void, Error>?
        private var result: Result<Void, Error>?

        init(
            destination: URL,
            resumeURL: URL,
            expectedBytes: Int64,
            onProgress: @escaping @Sendable (Int64) -> Void
        ) {
            self.destination = destination
            self.resumeURL = resumeURL
            self.expectedBytes = expectedBytes
            self.onProgress = onProgress
        }

        func finish(_ result: Result<Void, Error>) {
            lock.lock()
            if let continuation {
                self.continuation = nil
                lock.unlock()
                continuation.resume(with: result)
            } else if self.result == nil {
                self.result = result
                lock.unlock()
            } else {
                lock.unlock()
            }
        }

        func wait() async throws {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                if let result {
                    lock.unlock()
                    continuation.resume(with: result)
                } else {
                    self.continuation = continuation
                    lock.unlock()
                }
            }
        }
    }

    private let configuration: URLSessionConfiguration
    private let sessionLock = NSLock()
    private var createdSession: URLSession?
    private var session: URLSession {
        sessionLock.lock()
        defer { sessionLock.unlock() }
        if let createdSession { return createdSession }
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        createdSession = session
        return session
    }
    private let lock = NSLock()
    private var jobs: [Int: Job] = [:]

    init(configuration: URLSessionConfiguration = .default) {
        self.configuration = configuration
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 60 * 60
        // Airplane mode should fail now and be retryable, not wait in the background.
        configuration.waitsForConnectivity = false
        super.init()
    }

    func invalidate() {
        session.invalidateAndCancel()
    }

    /// Downloads every file into `staging`, verifying each SHA-256 and refusing
    /// (with the staging folder deleted) on the first mismatch.
    func download(_ model: ModelEntry, to staging: URL) -> AsyncThrowingStream<Double, Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task { [self] in
                do {
                    var doneBytes: Int64 = 0
                    for file in model.files {
                        try Task.checkCancellation()
                        let destination = staging.appendingPathComponent(file.path)
                        try await fetch(file, to: destination, modelRoot: staging) { written in
                            let fraction = Double(doneBytes + min(written, file.bytes)) / Double(max(model.bytes, 1))
                            continuation.yield(min(max(fraction, 0), 1))
                        }
                        doneBytes += file.bytes
                    }
                    try Task.checkCancellation()
                    try? FileManager.default.removeItem(at: staging.appendingPathComponent(".resume"))
                    continuation.yield(1)
                    continuation.finish()
                } catch {
                    if case ModelDownloadError.checksumMismatch = error {
                        try? FileManager.default.removeItem(at: staging)
                    }
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: One file

    private func fetch(
        _ file: ModelFile,
        to destination: URL,
        modelRoot: URL,
        onProgress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let manager = FileManager.default
        try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        // A file already verified in a previous attempt is not downloaded again.
        if manager.fileExists(atPath: destination.path),
           try await Self.hashMatches(file.sha256, at: destination) {
            onProgress(file.bytes)
            return
        }
        let resumeURL = modelRoot
            .appendingPathComponent(".resume", isDirectory: true)
            .appendingPathComponent("\(file.sha256).data")
        try manager.createDirectory(at: resumeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let job = Job(
            destination: destination,
            resumeURL: resumeURL,
            expectedBytes: file.bytes,
            onProgress: onProgress
        )
        let task: URLSessionDownloadTask
        if let resumeData = try? Data(contentsOf: resumeURL) {
            task = session.downloadTask(withResumeData: resumeData)
        } else {
            task = session.downloadTask(with: file.url)
        }
        register(job, for: task)
        task.resume()
        do {
            try await withTaskCancellationHandler {
                try await job.wait()
            } onCancel: {
                task.cancel(byProducingResumeData: { data in
                    if let data { try? data.write(to: resumeURL, options: .atomic) }
                })
                job.finish(.failure(CancellationError()))
            }
        } catch {
            throw error
        }
        guard try await Self.hashMatches(file.sha256, at: destination) else {
            throw ModelDownloadError.checksumMismatch(file.path)
        }
    }

    private func register(_ job: Job, for task: URLSessionDownloadTask) {
        lock.lock()
        jobs[task.taskIdentifier] = job
        lock.unlock()
    }

    private func job(for task: URLSessionTask) -> Job? {
        lock.lock()
        defer { lock.unlock() }
        return jobs[task.taskIdentifier]
    }

    private func release(_ task: URLSessionTask) {
        lock.lock()
        jobs[task.taskIdentifier] = nil
        lock.unlock()
    }

    // MARK: Hashing

    private static func hashMatches(_ expected: String, at url: URL) async throws -> Bool {
        let digest = try await Task.detached(priority: .utility) {
            try sha256(at: url)
        }.value
        return digest == expected
    }

    private static func sha256(at url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

extension ModelDownloader: URLSessionDownloadDelegate {
    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let job = job(for: downloadTask) else { return }
        // Resumed transfers can report -1 for the expected size; the manifest is authoritative.
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : job.expectedBytes
        if total > 0 {
            job.onProgress(min(totalBytesWritten, total))
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let job = job(for: downloadTask) else { return }
        if let response = downloadTask.response as? HTTPURLResponse, !(200..<300).contains(response.statusCode) {
            job.finish(.failure(ModelDownloadError.badStatus(response.statusCode)))
            return
        }
        do {
            let manager = FileManager.default
            if manager.fileExists(atPath: job.destination.path) {
                try manager.removeItem(at: job.destination)
            }
            try manager.moveItem(at: location, to: job.destination)
            try? manager.removeItem(at: job.resumeURL)
            job.finish(.success(()))
        } catch {
            job.finish(.failure(error))
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        defer { release(task) }
        guard let job = job(for: task), let error else { return }
        if let data = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            try? data.write(to: job.resumeURL, options: .atomic)
        }
        if (error as NSError).code == NSURLErrorCancelled {
            job.finish(.failure(CancellationError()))
        } else {
            job.finish(.failure(error))
        }
    }
}
