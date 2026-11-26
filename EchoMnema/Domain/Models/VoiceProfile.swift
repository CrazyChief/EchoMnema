import Foundation
import SwiftData

/// Custom voice trained on the Mac and imported as ONNX (`docs/01-architecture.md` §3).
@Model
final class CustomVoice {
    var id: UUID
    var name: String
    var modelPath: String
    var corpusPath: String?
    var baseVoiceID: String
    var trainedOn: Date?
    var createdAt: Date
    var notes: String?

    init(
        id: UUID = UUID(),
        name: String,
        modelPath: String,
        corpusPath: String? = nil,
        baseVoiceID: String,
        trainedOn: Date? = nil,
        createdAt: Date = .now,
        notes: String? = nil
    ) {
        self.id = id
        self.name = name
        self.modelPath = modelPath
        self.corpusPath = corpusPath
        self.baseVoiceID = baseVoiceID
        self.trainedOn = trainedOn
        self.createdAt = createdAt
        self.notes = notes
    }
}
