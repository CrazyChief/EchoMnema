import Foundation
import SwiftData
import SwiftUI

/// Category mutations live here so tests can verify the persistence rules
/// without driving the UI. Deletion never touches a book row.
@MainActor
enum CategoryStore {
    enum StoreError: LocalizedError {
        case emptyName

        var errorDescription: String? {
            switch self {
            case .emptyName: "A category needs a name."
            }
        }
    }

    static func bookCount(_ count: Int) -> String {
        count == 1 ? "1 book" : "\(count) books"
    }

    static func ordered(in context: ModelContext) throws -> [Category] {
        try context.fetch(FetchDescriptor<Category>(sortBy: [SortDescriptor(\Category.order)]))
    }

    @discardableResult
    static func create(_ name: String, in context: ModelContext) throws -> Category {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.emptyName }

        let next = (try ordered(in: context).map(\.order).max() ?? -1) + 1
        let category = Category(name: trimmed, order: next)
        context.insert(category)
        try context.save()
        return category
    }

    static func rename(_ category: Category, to name: String, in context: ModelContext) throws {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw StoreError.emptyName }

        category.name = trimmed
        try context.save()
    }

    /// The books survive; only their primary category is cleared to "Unsorted".
    static func delete(_ category: Category, in context: ModelContext) throws {
        for book in Array(category.books) {
            book.categories.removeAll { $0 == category }
        }
        context.delete(category)

        let remaining = try ordered(in: context).filter { $0 !== category }
        for (index, item) in remaining.enumerated() {
            item.order = index
        }
        try context.save()
    }

    static func assign(_ category: Category?, to books: [Book], in context: ModelContext) throws {
        for book in books {
            book.categories = category.map { [$0] } ?? []
        }
        try context.save()
    }

    static func move(_ category: Category, by offset: Int, in context: ModelContext) throws {
        var ordered = try ordered(in: context)
        guard let index = ordered.firstIndex(where: { $0 === category }) else { return }
        let target = index + offset
        guard ordered.indices.contains(target) else { return }

        ordered.swapAt(index, target)
        for (position, item) in ordered.enumerated() {
            item.order = position
        }
        try context.save()
    }
}

/// Create, rename, reorder and delete categories. Deleting is explicit about
/// the books surviving, because the destructive colour is otherwise ambiguous.
struct CategoriesSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.order) private var categories: [Category]

    @State private var newName = ""
    @State private var renaming: Category?
    @State private var renameText = ""
    @State private var pendingDelete: Category?
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.lg) {
                    addRow
                    if categories.isEmpty {
                        Text("No categories yet. Add one to group books without moving files.")
                            .flxFont(.footnote)
                            .foregroundStyle(theme.colors.mutedForeground)
                    } else {
                        FLXItemGroup {
                            ForEach(categories) { category in
                                row(category)
                            }
                        }
                    }
                }
                .padding(FLXSpacing.xl)
            }
        }
        .background(theme.colors.background.ignoresSafeArea())
        .confirmationDialog(deleteTitle, isPresented: deletePresented, titleVisibility: .visible) {
            Button("Delete category", role: .destructive) { deletePending() }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text(deleteMessage)
        }
        .alert("Rename category", isPresented: renamePresented) {
            TextField("Name", text: $renameText)
            Button("Save") { commitRename() }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .alert("Couldn't update categories", isPresented: errorPresented) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var header: some View {
        HStack {
            Text("Categories")
                .flxFont(.title3)
                .foregroundStyle(theme.colors.foreground)
            Spacer(minLength: FLXSpacing.lg)
            FLXButton("Done", variant: .ghost) { dismiss() }
        }
        .padding(.horizontal, FLXSpacing.xl)
        .padding(.top, FLXSpacing.xl)
    }

    private var addRow: some View {
        HStack(spacing: FLXSpacing.sm) {
            FLXTextField("New category", text: $newName)
            FLXButton("Add") { add() }
                .disabled(trimmedNewName.isEmpty)
        }
    }

    private func row(_ category: Category) -> some View {
        let index = categories.firstIndex(where: { $0 === category }) ?? 0

        return FLXItem(variant: .muted) {
            FLXItemContent {
                FLXItemTitle(category.name)
                FLXItemDescription(CategoryStore.bookCount(category.books.count))
            }
            FLXItemActions {
                Button { beginRename(category) } label: {
                    actionIcon("pencil")
                }
                .accessibilityLabel("Rename \(category.name)")

                Button { move(category, by: -1) } label: {
                    actionIcon("chevron.up")
                }
                .disabled(index == 0)
                .accessibilityLabel("Move \(category.name) up")

                Button { move(category, by: 1) } label: {
                    actionIcon("chevron.down")
                }
                .disabled(index == categories.count - 1)
                .accessibilityLabel("Move \(category.name) down")

                Button(role: .destructive) { pendingDelete = category } label: {
                    actionIcon("trash")
                }
                .accessibilityLabel("Delete \(category.name)")
            }
        }
    }

    private func actionIcon(_ name: String) -> some View {
        Image(systemName: name)
            .flxFont(.body)
            .foregroundStyle(theme.colors.foreground)
            .frame(width: FLXSpacing.xxl, height: FLXSpacing.xxl)
            .contentShape(Rectangle())
    }

    // MARK: Mutations

    private var trimmedNewName: String {
        newName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func add() {
        do {
            try CategoryStore.create(newName, in: modelContext)
            newName = ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func beginRename(_ category: Category) {
        renameText = category.name
        renaming = category
    }

    private func commitRename() {
        guard let renaming else { return }
        do {
            try CategoryStore.rename(renaming, to: renameText, in: modelContext)
            self.renaming = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func move(_ category: Category, by offset: Int) {
        do {
            try CategoryStore.move(category, by: offset, in: modelContext)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deletePending() {
        guard let pendingDelete else { return }
        do {
            try CategoryStore.delete(pendingDelete, in: modelContext)
            self.pendingDelete = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Delete copy

    private var deleteTitle: String {
        pendingDelete.map { "Delete \($0.name)?" } ?? "Delete category?"
    }

    private var deleteMessage: String {
        let count = pendingDelete?.books.count ?? 0
        return "\(CategoryStore.bookCount(count)) will move to Unsorted. Books are never deleted."
    }

    // MARK: Bindings

    private var deletePresented: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    private var renamePresented: Binding<Bool> {
        Binding(
            get: { renaming != nil },
            set: { if !$0 { renaming = nil } }
        )
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}
