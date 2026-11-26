import Foundation
import SwiftData

@Model
final class InstalledModel {
    var id: String
    var kind: String
    var version: String
    var localPath: String
    var bytes: Int64
    var sha256: String
    var ramClassGB: Int
    var installedAt: Date

    init(
        id: String,
        kind: String,
        version: String,
        localPath: String,
        bytes: Int64,
        sha256: String,
        ramClassGB: Int,
        installedAt: Date = .now
    ) {
        self.id = id
        self.kind = kind
        self.version = version
        self.localPath = localPath
        self.bytes = bytes
        self.sha256 = sha256
        self.ramClassGB = ramClassGB
        self.installedAt = installedAt
    }
}
