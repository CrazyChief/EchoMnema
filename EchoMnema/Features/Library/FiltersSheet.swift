import SwiftData
import SwiftUI

/// Filters sheet, in the blueprint order: category → tags → completion → sort
/// → Clear → primary. The grid behind it updates live because the binding is
/// the same state the library renders.
struct FiltersSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.order) private var categories: [Category]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @Binding var filters: FilterState
    let books: [Book]

    private var resultCount: Int {
        filters.count(in: books)
    }

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.xl) {
                    categorySection
                    tagsSection
                    completionSection
                    sortSection
                    if filters.isActive {
                        FLXButton("Clear", variant: .link) { filters.clear() }
                    }
                }
                .padding(FLXSpacing.xl)
            }
            footer
        }
        .background(theme.colors.background.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text("Filters")
                .flxFont(.title2, weight: .semibold)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(FilterCount.label(resultCount))
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FLXSpacing.xl)
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            sectionTitle("Category")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: FLXSpacing.sm) {
                    chip("All", filter: .all)
                    ForEach(categories) { category in
                        chip(category.name, filter: .category(category))
                    }
                    chip("Unsorted", filter: .unsorted)
                }
            }
            .defaultScrollAnchor(.leading)
        }
    }

    private var tagsSection: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            sectionTitle("Tags")
            if tags.isEmpty {
                Text("No tags yet. Add tags from a book's metadata.")
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 96), spacing: FLXSpacing.sm, alignment: .leading)],
                    alignment: .leading,
                    spacing: FLXSpacing.sm
                ) {
                    ForEach(tags) { tag in
                        tagChip(tag)
                    }
                }
            }
        }
    }

    private var completionSection: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            sectionTitle("Completion")
            FLXSegmentedControl("Completion", selection: $filters.completion) {
                ForEach(CompletionFilter.allCases) { filter in
                    Text(filter.label).tag(filter)
                }
            }
        }
    }

    private var sortSection: some View {
        HStack {
            sectionTitle("Sort")
            Spacer(minLength: FLXSpacing.md)
            FLXPicker("Sort by", selection: $filters.sort) {
                ForEach(LibrarySort.allCases) { sort in
                    Text(sort.label).tag(sort)
                }
            }
        }
    }

    private var footer: some View {
        FLXButton(FilterCount.showButtonTitle(resultCount), variant: .primary) {
            dismiss()
        }
        .padding(FLXSpacing.xl)
    }

    private func chip(_ title: String, filter: CategoryFilter) -> some View {
        let isSelected = filters.category == filter
        return Button {
            filters.category = isSelected ? .all : filter
        } label: {
            FLXBadge(isSelected ? "✓ \(title)" : title, variant: isSelected ? .primary : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(isSelected ? "Removes the category filter" : "Filters by \(title)")
    }

    private func tagChip(_ tag: Tag) -> some View {
        let isSelected = filters.tags.contains(tag)
        return Button {
            if isSelected {
                filters.tags.remove(tag)
            } else {
                filters.tags.insert(tag)
            }
        } label: {
            FLXBadge(isSelected ? "✓ \(tag.name)" : tag.name, variant: isSelected ? .primary : .secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tag.name)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityHint(isSelected ? "Removes the tag filter" : "Filters by tag \(tag.name)")
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .flxFont(.caption, weight: .semibold)
            .foregroundStyle(theme.colors.mutedForeground)
            .accessibilityAddTraits(.isHeader)
    }
}
