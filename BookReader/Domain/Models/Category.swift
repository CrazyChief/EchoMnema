import Foundation
import SwiftData

@Model
final class Category {
    var name: String
    var order: Int
    var books: [Book] = []

    init(name: String, order: Int = 0) {
        self.name = name
        self.order = order
    }
}
