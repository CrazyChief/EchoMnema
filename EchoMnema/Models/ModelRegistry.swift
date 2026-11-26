import Foundation
import Observation
import SwiftData

enum ModelRegistryError: LocalizedError, Equatable {
    case notInstalled(String)
    case incompatible(String)
    case replacementRequired
    case replacementKindMismatch

    var errorDescription: String? {
        switch self {
        case .notInstalled(let name): "\(name) is not installed."
        case .incompatible(let name): "\(name) needs more memory than this iPhone gives the app."
        case .replacementRequired: "Choose another model before deleting the active one."
        case .replacementKindMismatch: "The replacement must do the same job as the model you delete."
        }
    }
}

/// What playback should do before speaking: use a model, or send the user to
/// the download flow. T033 consumes this seam; the model manager owns the state.
enum PlaybackGate: Equatable {
    case ready(ModelEntry)
    case needsDownload(ModelEntry)
}

/// Manifest rules, installed rows and download state in one place. Views ask
/// for rows; tests drive the same API without rendering.
@MainActor
@Observable
final class ModelRegistry {
    enum DownloadPhase: Equatable {
        case idle
        case downloading(Double)
        case verifying
        case failed(String)
    }

    struct Row: Identifiable {
        let model: ModelEntry
        let installed: InstalledModel?
        let isActive: Bool
        let isCompatible: Bool
        var phase: DownloadPhase
        var canResume: Bool
        var id: String { model.id }
    }

    let manifest: ModelManifest
    let deviceRAMClass: Int
    let storageRoot: URL
    private let context: ModelContext
    private let defaults: UserDefaults
    private let downloader: ModelDownloader
    private var tasks: [String: Task<Void, Never>] = [:]

    var showsAll = false

    init(
        manifest: ModelManifest,
        context: ModelContext,
        storageRoot: URL? = nil,
        deviceRAMBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        defaults: UserDefaults = .standard,
        downloader: ModelDownloader = ModelDownloader()
    ) {
        self.manifest = manifest
        self.context = context
        self.storageRoot = storageRoot ?? Self.defaultStorageRoot
        self.deviceRAMClass = Self.ramClass(for: deviceRAMBytes)
        self.defaults = defaults
        self.downloader = downloader
        refreshResumeFlags()
    }

    // MARK: Paths

    nonisolated static var defaultStorageRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Models", isDirectory: true)
    }

    /// Marketing RAM classes are 2/4/6/8 GB. `physicalMemory` on a 6 GB iPhone
    /// reports ~5.3 GiB, so round up to the next class rather than truncating.
    nonisolated static func ramClass(for bytes: UInt64) -> Int {
        let gib = 1_073_741_824.0
        return [2, 4, 6, 8].first { Double($0) * gib >= Double(bytes) } ?? 8
    }

    private func stagingRoot(for model: ModelEntry) -> URL {
        storageRoot
            .appendingPathComponent(".staging", isDirectory: true)
            .appendingPathComponent(model.id, isDirectory: true)
            .appendingPathComponent(model.version, isDirectory: true)
    }

    private func installRoot(for model: ModelEntry) -> URL {
        storageRoot
            .appendingPathComponent(model.id, isDirectory: true)
            .appendingPathComponent(model.version, isDirectory: true)
    }

    // MARK: Installed rows

    func isCompatible(_ model: ModelEntry) -> Bool {
        model.ramClass <= deviceRAMClass
    }

    func installedRow(_ id: String) -> InstalledModel? {
        try? context.fetch(FetchDescriptor<InstalledModel>(predicate: #Predicate { $0.id == id })).first
    }

    private func activeKey(_ kind: ModelKind) -> String {
        "models.active.\(kind.rawValue)"
    }

    func activeID(_ kind: ModelKind) -> String? {
        defaults.string(forKey: activeKey(kind))
    }

    func activeModel(_ kind: ModelKind) -> ModelEntry? {
        guard let id = activeID(kind), installedRow(id) != nil else { return nil }
        return manifest.model(id: id)
    }

    func isActive(_ model: ModelEntry) -> Bool {
        activeID(model.kind) == model.id && installedRow(model.id) != nil
    }

    func setActive(_ id: String) throws {
        guard manifest.model(id: id) != nil, installedRow(id) != nil else {
            throw ModelRegistryError.notInstalled(id)
        }
        guard let model = manifest.model(id: id) else { return }
        defaults.set(id, forKey: activeKey(model.kind))
    }

    // MARK: Rows

    var rows: [Row] {
        // One fetch per render, not one per row.
        let installed = (try? context.fetch(FetchDescriptor<InstalledModel>())) ?? []
        let byID = Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0) })
        return manifest.models.map { model in
            Row(
                model: model,
                installed: byID[model.id],
                isActive: activeID(model.kind) == model.id && byID[model.id] != nil,
                isCompatible: isCompatible(model),
                phase: phase(model.id),
                canResume: resumable.contains(model.id)
            )
        }
    }

    /// Compatible models first, then installed before not installed, then active.
    /// `Show all` is the only way a model above the device's RAM class appears.
    var visibleRows: [Row] {
        rows
            .filter { showsAll || $0.isCompatible }
            .sorted { lhs, rhs in
                if lhs.isCompatible != rhs.isCompatible { return lhs.isCompatible }
                if (lhs.installed != nil) != (rhs.installed != nil) { return lhs.installed != nil }
                if lhs.isActive != rhs.isActive { return lhs.isActive }
                if lhs.model.kind != rhs.model.kind { return lhs.model.kind == .tts }
                return lhs.model.displayName < rhs.model.displayName
            }
    }

    func phase(_ id: String) -> DownloadPhase {
        phases[id] ?? .idle
    }

    private var phases: [String: DownloadPhase] = [:]
    private var lastProgress: [String: Double] = [:]
    private var resumable: Set<String> = []

    func replacementCandidates(for model: ModelEntry) -> [ModelEntry] {
        manifest.models(kind: model.kind)
            .filter { $0.id != model.id && isCompatible($0) }
    }

    // MARK: Download

    func startDownload(_ id: String) {
        guard tasks[id] == nil, phases[id] != .verifying, let model = manifest.model(id: id) else { return }
        guard isCompatible(model) else {
            phases[id] = .failed(ModelRegistryError.incompatible(model.displayName).localizedDescription)
            return
        }
        phases[id] = .downloading(0)
        lastProgress[id] = 0
        tasks[id] = Task { [weak self] in
            guard let self else { return }
            await self.download(model)
        }
    }

    func cancelDownload(_ id: String) {
        // Keep the task registered until it unwinds: otherwise a second tap
        // could start a concurrent download into the same staging folder.
        tasks[id]?.cancel()
        phases[id] = .idle
        lastProgress[id] = nil
        // `resumeData` is produced asynchronously after the task cancels.
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            self?.refreshResumeFlags()
        }
    }

    func retry(_ id: String) {
        phases[id] = .idle
        lastProgress[id] = nil
        startDownload(id)
    }

    private func download(_ model: ModelEntry) async {
        let staging = stagingRoot(for: model)
        do {
            for try await fraction in downloader.download(model, to: staging) {
                // 1 % steps keep the list responsive while a large file streams.
                let last = lastProgress[model.id] ?? 0
                if fraction == 1 || fraction - last >= 0.01 {
                    lastProgress[model.id] = fraction
                    phases[model.id] = .downloading(fraction)
                }
            }
            // A cancelled consumer ends its `for await` normally; without this
            // check a stop mid-download would install the partial folder.
            try Task.checkCancellation()
            phases[model.id] = .verifying
            try finalize(model, staging: staging)
            phases[model.id] = .idle
            if activeID(model.kind) == nil {
                defaults.set(model.id, forKey: activeKey(model.kind))
            }
        } catch is CancellationError {
            phases[model.id] = .idle
        } catch {
            phases[model.id] = .failed(error.localizedDescription)
        }
        lastProgress[model.id] = nil
        refreshResumeFlags()
        tasks[model.id] = nil
    }

    private func finalize(_ model: ModelEntry, staging: URL) throws {
        let manager = FileManager.default
        let destination = installRoot(for: model)
        try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if manager.fileExists(atPath: destination.path) {
            try manager.removeItem(at: destination)
        }
        try manager.moveItem(at: staging, to: destination)
        // `.staging/<id>` is empty once the version folder moved out.
        try? manager.removeItem(at: staging.deletingLastPathComponent())

        if let existing = installedRow(model.id) {
            context.delete(existing)
        }
        context.insert(InstalledModel(
            id: model.id,
            kind: model.kind.rawValue,
            version: model.version,
            localPath: destination.path,
            bytes: model.bytes,
            sha256: model.sha256,
            ramClassGB: model.ramClass
        ))
        try context.save()
    }

    private func canResume(_ model: ModelEntry) -> Bool {
        let resumeFolder = stagingRoot(for: model).appendingPathComponent(".resume", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: resumeFolder.path) else { return false }
        return !files.isEmpty
    }

    private func refreshResumeFlags() {
        resumable = Set(manifest.models.filter(canResume).map(\.id))
    }

    // MARK: Delete

    /// Removing the active model requires a replacement of the same kind that
    /// fits this device. A replacement that is not installed is downloaded next.
    func delete(_ id: String, replacingActiveWith replacementID: String?) throws {
        guard let model = manifest.model(id: id), let row = installedRow(id) else {
            throw ModelRegistryError.notInstalled(id)
        }
        let wasActive = isActive(model)
        var downloadReplacement: String?
        if wasActive {
            guard let replacementID, let replacement = manifest.model(id: replacementID), replacement.id != model.id else {
                throw ModelRegistryError.replacementRequired
            }
            guard replacement.kind == model.kind else { throw ModelRegistryError.replacementKindMismatch }
            guard isCompatible(replacement) else { throw ModelRegistryError.incompatible(replacement.displayName) }
            if installedRow(replacement.id) != nil {
                defaults.set(replacement.id, forKey: activeKey(model.kind))
            } else {
                defaults.removeObject(forKey: activeKey(model.kind))
                downloadReplacement = replacement.id
            }
        }
        let folder = storageRoot.appendingPathComponent(id, isDirectory: true)
        if FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.removeItem(at: folder)
        }
        context.delete(row)
        try context.save()
        if let downloadReplacement { startDownload(downloadReplacement) }
    }

    // MARK: Playback

    /// Never answer "no model" and let playback fail silently: either an
    /// installed model is ready, or the caller is sent to the download flow.
    func playbackGate(for kind: ModelKind) -> PlaybackGate? {
        if let active = activeModel(kind) { return .ready(active) }
        let installed = manifest.models(kind: kind).first { installedRow($0.id) != nil }
        if let installed { return .ready(installed) }
        let compatible = manifest.models(kind: kind).filter(isCompatible)
        // A replacement chosen during deletion is already downloading; keep
        // pointing playback at it instead of the first model in manifest order.
        if let pending = compatible.first(where: { tasks[$0.id] != nil || phase($0.id) != .idle }) {
            return .needsDownload(pending)
        }
        // Even when nothing fits, hand playback the first model so the UI can
        // explain the RAM refusal instead of stopping with no reason.
        guard let candidate = compatible.first ?? manifest.models(kind: kind).first else { return nil }
        return .needsDownload(candidate)
    }
}
