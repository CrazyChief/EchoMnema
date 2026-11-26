import SwiftUI

/// The two designed empty states. Both live inside `FLXEmpty`, so the icon,
/// toned media surface and action spacing come from the shared component.
struct LibraryEmptyView: View {
    let onImport: () -> Void

    var body: some View {
        FLXEmpty {
            FLXEmptyHeader {
                FLXEmptyMedia(variant: .icon) {
                    Image("AppMark")
                        .resizable()
                        .scaledToFit()
                        .accessibilityHidden(true)
                }
                FLXEmptyTitle("No books yet")
                FLXEmptyDescription("Import EPUB, TXT, PDF, or FB2 files to begin listening.")
            }
            FLXEmptyContent {
                // The floating import button is this screen's one emerald fill.
                FLXButton(
                    "Import books",
                    systemImage: "square.and.arrow.down",
                    variant: .secondary,
                    action: onImport
                )
            }
        }
    }
}

struct LibraryFilteredEmptyView: View {
    let onClear: () -> Void

    var body: some View {
        FLXEmpty {
            FLXEmptyHeader {
                FLXEmptyMedia(variant: .icon) {
                    Image(systemName: "line.3.horizontal.decrease")
                }
                FLXEmptyTitle("Nothing matches these filters")
                FLXEmptyDescription("Clear a filter or choose another category.")
            }
            FLXEmptyContent {
                FLXButton("Clear filters", variant: .secondary, action: onClear)
            }
        }
    }
}

/// One in-flight import as a cover tile. It keeps the grid's card shape and
/// spacing so the layout does not jump when the real cover replaces it.
struct LibrarySkeletonTile: View {
    @Environment(\.flxTheme) private var theme

    let fileName: String

    var body: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            Color.clear
                .aspectRatio(2.0 / 3.0, contentMode: .fit)
                .overlay { FLXSkeleton() }
                .clipShape(RoundedRectangle(cornerRadius: theme.radius.md))

            FLXSkeleton()
                .frame(height: 14)
            FLXSkeleton()
                .frame(height: 10)
                .padding(.trailing, FLXSpacing.xxl)
        }
        .padding(FLXSpacing.lg)
        .background(theme.colors.card)
        .clipShape(RoundedRectangle(cornerRadius: theme.radius.lg))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Importing \(fileName)")
    }
}
