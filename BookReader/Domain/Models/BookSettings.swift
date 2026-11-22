import Foundation
import SwiftData

@Model
final class BookSettings {
    var ttsModelID: String?
    var voiceID: String?
    var translationEngine: String?
    var targetLanguage: String?
    /// Raw `TranslationDisplayMode` case name; nil shows interleaved.
    var translationDisplayMode: String?
    var extraPrompt: String?
    var speakingRate: Float
    /// nil inherits the global `FLXReading.Defaults` values.
    var readingSize: Double?
    var readingLineHeight: Double?
    /// Raw `FLXReadingFont` case name.
    var readingFont: String?
    var book: Book?

    init(
        ttsModelID: String? = nil,
        voiceID: String? = nil,
        translationEngine: String? = nil,
        targetLanguage: String? = nil,
        translationDisplayMode: String? = nil,
        extraPrompt: String? = nil,
        speakingRate: Float = 1,
        readingSize: Double? = nil,
        readingLineHeight: Double? = nil,
        readingFont: String? = nil
    ) {
        self.ttsModelID = ttsModelID
        self.voiceID = voiceID
        self.translationEngine = translationEngine
        self.targetLanguage = targetLanguage
        self.translationDisplayMode = translationDisplayMode
        self.extraPrompt = extraPrompt
        self.speakingRate = speakingRate
        self.readingSize = readingSize
        self.readingLineHeight = readingLineHeight
        self.readingFont = readingFont
    }
}
