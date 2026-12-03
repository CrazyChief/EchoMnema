import SwiftData
import SwiftUI

/// Which category the grid shows. "Unsorted" is a filter state, not a row.
enum CategoryFilter: Hashable {
    case all
    case unsorted
    case category(Category)

    // Conformance is written out because `Category` is a SwiftData model: whether it
    // synthesises `Hashable` depends on the SDK, so letting the compiler infer this
    // enum's conformance makes the file compile on one toolchain and not another.
    // Identity is `persistentModelID`, which is what the library already treats as
    // the category's identity (see the stale-filter check in `LibraryView`).
    static func == (lhs: CategoryFilter, rhs: CategoryFilter) -> Bool {
        switch (lhs, rhs) {
        case (.all, .all), (.unsorted, .unsorted):
            return true
        case let (.category(left), .category(right)):
            return left.persistentModelID == right.persistentModelID
        default:
            return false
        }
    }

    func hash(into hasher: inout Hasher) {
        switch self {
        case .all:
            hasher.combine(0)
        case .unsorted:
            hasher.combine(1)
        case .category(let category):
            hasher.combine(2)
            hasher.combine(category.persistentModelID)
        }
    }

    func matches(_ book: Book) -> Bool {
        switch self {
        case .all: true
        case .unsorted: book.categories.isEmpty
        case .category(let category): book.categories.contains(category)
        }
    }
}

/// Ordered single-select control for the metadata editor. The list is the same
/// `Category.order` the library chips use, so a rename or move shows up here too.
struct CategoryPicker: View {
    @Query(sort: \Category.order) private var categories: [Category]
    @Binding var selection: Category?

    var body: some View {
        FLXPicker(selection?.name ?? "Unsorted", selection: $selection) {
            Text("Unsorted").tag(Category?.none)
            ForEach(categories) { category in
                Text(category.name).tag(Category?.some(category))
            }
        }
    }
}

/// Single-select category chips: All → categories in `order` → Unsorted.
/// Tapping the active chip removes the filter.
struct CategoryChipBar: View {
    let categories: [Category]
    @Binding var selection: CategoryFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: FLXSpacing.sm) {
                chip("All", filter: .all)
                ForEach(categories) { category in
                    chip(category.name, filter: .category(category))
                }
                chip("Unsorted", filter: .unsorted)
            }
            .padding(.horizontal, FLXSpacing.lg)
        }
        .defaultScrollAnchor(.leading)
    }

    private func chip(_ title: String, filter: CategoryFilter) -> some View {
        let isSelected = selection == filter
        return Button {
            selection = isSelected ? .all : filter
        } label: {
            FLXBadge(isSelected ? "✓ \(title)" : title, variant: isSelected ? .primary : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(isSelected ? "Removes the filter" : "Filters the library by \(title)")
    }
}

/// Assigns one category (or Unsorted) to a set of books, then closes.
/// Used by the tile context menu and the filtered-list bulk action.
struct MoveBooksSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.order) private var categories: [Category]

    let books: [Book]

    @State private var managing = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.md) {
                    Text("Move \(CategoryStore.bookCount(books.count)) to")
                        .flxFont(.footnote)
                        .foregroundStyle(theme.colors.mutedForeground)

                    FLXItemGroup {
                        choice(nil)
                        ForEach(categories) { category in
                            choice(category)
                        }
                    }

                    FLXButton("Manage categories…", variant: .secondary) { managing = true }
                }
                .padding(FLXSpacing.xl)
            }
            .background(theme.colors.background.ignoresSafeArea())
            .navigationTitle("Move books")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .flxSheet(isPresented: $managing) { CategoriesSheet() }
        .alert("Couldn't move books", isPresented: errorPresented) {
            Button("Close", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func choice(_ category: Category?) -> some View {
        let name = category?.name ?? "Unsorted"
        let detail = category.map { CategoryStore.bookCount($0.books.count) } ?? "No category"

        return Button {
            do {
                try CategoryStore.assign(category, to: books, in: modelContext)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        } label: {
            FLXItem(variant: .muted) {
                FLXItemMedia(variant: .icon) {
                    Image(systemName: "folder")
                }
                FLXItemContent {
                    FLXItemTitle(name)
                    FLXItemDescription(detail)
                }
                Image(systemName: "chevron.right")
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
        }
        .buttonStyle(.plain)
        .accessibilityHint("Moves the selected books to \(name)")
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }
}
