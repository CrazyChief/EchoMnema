import SwiftUI

/// Active filters as removable chips. The Filters control stays visible so the
/// sheet is always one tap away; Clear appears only when the state is non-empty.
struct FilterBar: View {
    @Binding var filters: FilterState
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: FLXSpacing.sm) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: FLXSpacing.sm) {
                    FLXButton("Filters", systemImage: "line.3.horizontal.decrease", variant: .secondary) {
                        onOpen()
                    }

                    if case .category(let category) = filters.category {
                        chip(category.name) { filters.category = .all }
                    } else if filters.category == .unsorted {
                        chip("Unsorted") { filters.category = .all }
                    }

                    ForEach(filters.tags.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { tag in
                        chip(tag.name) { filters.tags.remove(tag) }
                    }

                    if filters.completion != .any {
                        chip(filters.completion.label) { filters.completion = .any }
                    }
                }
            }
            .defaultScrollAnchor(.leading)

            if filters.isActive {
                FLXButton("Clear", variant: .link) { filters.clear() }
            }
        }
        .padding(.horizontal, FLXSpacing.lg)
    }

    private func chip(_ title: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            FLXBadge("✓ \(title)", variant: .primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue("Selected")
        .accessibilityHint("Removes the \(title) filter")
    }
}
