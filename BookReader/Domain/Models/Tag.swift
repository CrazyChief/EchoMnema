import Foundation
import SwiftData

@Model
final class Tag {
    var name: String
    var color: String?
    var books: [Book] = []

    init(name: String, color: String? = nil) {
        self.name = name
        self.color = color
    }
}
