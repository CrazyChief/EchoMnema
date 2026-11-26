import SwiftData
import SwiftUI

/// Tag mutations live here so tests can verify normalisation and persistence
/// without driving the UI. Removing the last book never deletes the tag row;
/// orphan cleanup belongs to settings.
@MainActor
enum TagStore {
    enum StoreError: LocalizedError {
        case emptyName

        var errorDescription: String? {
            switch self {
            case .emptyName: "A tag needs a name."
            }
        }
    }

    static func find(_ raw: String, in context: ModelContext) throws -> Tag? {
        guard let key = Tag.normalised(raw)?.key else { return nil }
        var descriptor = FetchDescriptor<Tag>(predicate: #Predicate { $0.nameKey == key })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// First-seen display casing wins: an existing row is returned unchanged.
    @discardableResult
    static func resolve(_ raw: String, in context: ModelContext) throws -> Tag {
        guard let normalised = Tag.normalised(raw) else { throw StoreError.emptyName }
        if let existing = try find(raw, in: context) { return existing }
        let tag = Tag(name: normalised.name)
        context.insert(tag)
        return tag
    }

    /// Resolves a whole draft in one pass, dropping case/whitespace duplicates.
    static func resolve(_ names: [String], in context: ModelContext) throws -> [Tag] {
        var seen: Set<String> = []
        var tags: [Tag] = []
        for raw in names {
            guard let name = Tag.normalised(raw), seen.insert(name.key).inserted else { continue }
            tags.append(try resolve(name.name, in: context))
        }
        return tags
    }

    static func assign(_ names: [String], to book: Book, in context: ModelContext) throws {
        book.tags = try resolve(names, in: context)
        try context.save()
    }

    static func suggestions(for raw: String, among tags: [Tag], excluding selected: [Tag] = []) -> [Tag] {
        guard let key = Tag.normalised(raw)?.key else { return [] }
        let taken = Set(selected.map(\.nameKey))
        return tags
            .filter { $0.nameKey.hasPrefix(key) && !taken.contains($0.nameKey) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

/// Edits the tag names a metadata draft will save. Nothing is written until the
/// sheet saves, so Cancel leaves no orphan tag rows behind.
struct TagEditor: View {
    @Query(sort: \Tag.name) private var knownTags: [Tag]
    @Binding var tags: [String]

    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            if !tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: FLXSpacing.sm) {
                        ForEach(tags, id: \.self) { name in
                            Button { remove(name) } label: {
                                FLXBadge("\(name) ×", variant: .secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove tag \(name)")
                        }
                    }
                }
                .defaultScrollAnchor(.leading)
            }

            HStack(spacing: FLXSpacing.sm) {
                FLXTextField("Add a tag", text: $draft)
                    .onSubmit { add() }
                FLXButton("Add", variant: .secondary) { add() }
                    .disabled(Tag.normalised(draft) == nil)
            }

            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: FLXSpacing.sm) {
                        ForEach(suggestions) { tag in
                            Button { add(tag.name) } label: {
                                FLXBadge(tag.name, variant: .secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add tag \(tag.name)")
                        }
                    }
                }
                .defaultScrollAnchor(.leading)
            }
        }
    }

    private var suggestions: [Tag] {
        guard let key = Tag.normalised(draft)?.key else { return [] }
        let taken = Set(tags.compactMap { Tag.normalised($0)?.key })
        return knownTags
            .filter { $0.nameKey.hasPrefix(key) && !taken.contains($0.nameKey) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func add(_ raw: String? = nil) {
        guard let input = Tag.normalised(raw ?? draft) else { return }
        let display = knownTags.first { $0.nameKey == input.key }?.name ?? input.name
        if !tags.contains(where: { Tag.normalised($0)?.key == input.key }) {
            tags.append(display)
        }
        draft = ""
    }

    private func remove(_ name: String) {
        let key = Tag.normalised(name)?.key
        tags.removeAll { Tag.normalised($0)?.key == key }
    }
}
