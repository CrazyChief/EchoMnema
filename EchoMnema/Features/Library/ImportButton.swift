import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Import entry point. The library owns the batch so it can keep the grid and
/// its skeletons alive while this button is replaced by the empty state.
///
/// The FAB is the Library screen's one emerald fill; it floats over content and
/// never becomes a toolbar bar button.
struct ImportButton: View {
    @Environment(\.flxTheme) private var theme

    let action: () -> Void

    static let contentTypes: [UTType] = {
        var types: [UTType] = [.epub, .pdf, .plainText]
        if let fb2 = UTType(filenameExtension: "fb2") { types.append(fb2) }
        return types
    }()

    var body: some View {
        Button(action: action) {
            Image(systemName: "square.and.arrow.down")
                .flxFont(.title2, weight: .semibold)
                .foregroundStyle(theme.colors.primaryForeground)
                .frame(width: 56, height: 56)
                .background(theme.colors.primary)
                .clipShape(Circle())
                .flxShadow(.glow)
                .contentShape(Circle())
        }
        .buttonStyle(ImportFABButtonStyle())
        .accessibilityLabel("Import books")
    }
}

/// The design-system press response, without FLXButton's label padding and radius.
private struct ImportFABButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? FLXOpacity.pressed : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct ImportToast: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    /// Batch failures and duplicates for the tap-through detail sheet.
    var details: [String] = []
}

/// The batch report behind "Imported 4 of 5": the toast carries the count and
/// the detail list waits for one tap instead of being read out over the grid.
struct ImportDetailsSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let toast: ImportToast

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            HStack(alignment: .firstTextBaseline) {
                Text("Import details")
                    .flxFont(.title2, weight: .semibold)
                    .foregroundStyle(theme.colors.foreground)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: FLXSpacing.md)
                FLXButton("Done", variant: .link) { dismiss() }
            }
            .padding(FLXSpacing.xl)

            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.md) {
                    ForEach(Array(toast.details.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .flxFont(.subheadline)
                            .foregroundStyle(theme.colors.foreground)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, FLXSpacing.xl)
                .padding(.bottom, FLXSpacing.xl)
            }
        }
        .background(theme.colors.background.ignoresSafeArea())
    }
}

/// Opens the system document picker and hands back security-scoped URLs.
struct DocumentPicker: UIViewControllerRepresentable {
    let contentTypes: [UTType]
    let onPick: ([URL]) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: false)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }
    }
}
