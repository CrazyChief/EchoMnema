import Foundation
import SwiftData

@Model
final class Tag {
    var name: String
    /// Case-folded, whitespace-collapsed name. The unique column is the only
    /// case-insensitive constraint SwiftData offers.
    @Attribute(.unique) var nameKey: String = ""
    var color: String?
    var books: [Book] = []

    init(name: String, color: String? = nil) {
        let normalised = Self.normalised(name)
        self.name = normalised?.name ?? name
        self.nameKey = normalised?.key ?? name.lowercased()
        self.color = color
    }

    /// Trim, collapse whitespace runs, and case-fold for comparison. The display
    /// keeps the caller's casing so the first tag to use it wins.
    static func normalised(_ raw: String) -> (name: String, key: String)? {
        let name = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !name.isEmpty else { return nil }
        return (name, name.lowercased())
    }
}
