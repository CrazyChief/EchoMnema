import Foundation
import SwiftData

@Model
final class BookSettings {
    var ttsModelID: String?
    var voiceID: String?
    var translationEngine: String?
    var targetLanguage: String?
    var extraPrompt: String?
    var speakingRate: Float
    var book: Book?

    init(
        ttsModelID: String? = nil,
        voiceID: String? = nil,
        translationEngine: String? = nil,
        targetLanguage: String? = nil,
        extraPrompt: String? = nil,
        speakingRate: Float = 1
    ) {
        self.ttsModelID = ttsModelID
        self.voiceID = voiceID
        self.translationEngine = translationEngine
        self.targetLanguage = targetLanguage
        self.extraPrompt = extraPrompt
        self.speakingRate = speakingRate
    }
}
