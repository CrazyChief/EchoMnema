import Foundation

/// What a model is used for. One active model per kind is offered to playback.
enum ModelKind: String, Codable, CaseIterable, Sendable {
    case tts
    case translation

    var label: String {
        switch self {
        case .tts: "Narration"
        case .translation: "Translation"
        }
    }
}

/// One file inside a model folder. `path` is relative to the install folder.
struct ModelFile: Codable, Hashable, Sendable {
    let path: String
    let url: URL
    let bytes: Int64
    let sha256: String
}

/// A downloadable model. `bytes` and every file size are copied from the
/// Hugging Face API tree; `ramClass` is the minimum device class justified by
/// `docs/00-analysis.md` §2.3b (6 GB or 8 GB — no smaller row exists there).
struct ModelEntry: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let kind: ModelKind
    let displayName: String
    let version: String
    /// Source page, shown beside the licence.
    let url: URL
    /// Sum of `files[].bytes`. The storage screen and progress read this.
    let bytes: Int64
    /// SHA-256 of the primary (largest) file; every file is also verified
    /// individually with `files[].sha256` after download.
    let sha256: String
    let ramClass: Int
    let license: String
    let licenseURL: URL
    let files: [ModelFile]
}

struct ModelManifest: Codable, Sendable {
    let models: [ModelEntry]

    enum ManifestError: LocalizedError, Equatable {
        case invalid(String)

        var errorDescription: String? {
            switch self {
            case .invalid(let reason): reason
            }
        }
    }

    static func load(from url: URL) throws -> ModelManifest {
        try decode(try Data(contentsOf: url))
    }

    static func decode(_ data: Data) throws -> ModelManifest {
        let manifest: ModelManifest
        do {
            manifest = try JSONDecoder().decode(ModelManifest.self, from: data)
        } catch {
            throw ManifestError.invalid("The model manifest is not readable: \(error.localizedDescription)")
        }
        try manifest.validate()
        return manifest
    }

    /// Parsed once at the boundary: the UI never has to defend against a
    /// manifest whose stated size disagrees with its files.
    func validate() throws {
        guard !models.isEmpty else { throw ManifestError.invalid("The model manifest is empty.") }
        var ids = Set<String>()
        for model in models {
            guard ids.insert(model.id).inserted else {
                throw ManifestError.invalid("Duplicate model id \(model.id).")
            }
            guard !model.files.isEmpty else {
                throw ManifestError.invalid("\(model.displayName) has no files.")
            }
            let total = model.files.reduce(Int64(0)) { $0 + $1.bytes }
            guard total == model.bytes else {
                throw ManifestError.invalid("\(model.displayName) says \(model.bytes) bytes but its files total \(total).")
            }
            guard !model.files.contains(where: { $0.sha256.count != 64 }) else {
                throw ManifestError.invalid("\(model.displayName) has a malformed SHA-256.")
            }
            guard [2, 4, 6, 8].contains(model.ramClass) else {
                throw ManifestError.invalid("\(model.displayName) has an unsupported RAM class \(model.ramClass).")
            }
        }
    }

    func model(id: String) -> ModelEntry? {
        models.first { $0.id == id }
    }

    func models(kind: ModelKind) -> [ModelEntry] {
        models.filter { $0.kind == kind }
    }
}
