import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Import entry point: opens the system document picker, streams per-file progress,
/// and reports the batch as one toast with each failure named.
struct ImportButton: View {
    var variant: FLXButtonVariant = .primary

    @Binding var successToast: ImportToast?
    @Binding var failureToast: ImportToast?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.flxTheme) private var theme
    @State private var isPicking = false
    @State private var active: [UUID: ImportUpdate] = [:]
    @State private var service: ImportService?

    static let contentTypes: [UTType] = {
        var types: [UTType] = [.epub, .pdf, .plainText]
        if let fb2 = UTType(filenameExtension: "fb2") { types.append(fb2) }
        return types
    }()

    var body: some View {
        VStack(spacing: FLXSpacing.sm) {
            FLXButton("Import books", systemImage: "square.and.arrow.down", variant: variant) {
                isPicking = true
            }

            if !active.isEmpty {
                VStack(spacing: FLXSpacing.xs) {
                    ForEach(active.values.sorted { $0.fileName < $1.fileName }) { update in
                        HStack(spacing: FLXSpacing.sm) {
                            FLXProgressView()
                                .controlSize(.small)
                            VStack(alignment: .leading, spacing: FLXSpacing.xs / 2) {
                                Text(update.fileName)
                                    .flxFont(.footnote)
                                    .foregroundStyle(theme.colors.foreground)
                                    .lineLimit(1)
                                Text(phaseLabel(update.phase))
                                    .flxFont(.caption)
                                    .foregroundStyle(theme.colors.mutedForeground)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.default, value: active)
        .sheet(isPresented: $isPicking) {
            DocumentPicker(contentTypes: Self.contentTypes) { urls in
                isPicking = false
                importFiles(urls)
            }
            .ignoresSafeArea()
        }
        #if DEBUG
        // Lets a UI run drive the same path as the picker without tapping Files.
        .task {
            if ProcessInfo.processInfo.environment["BOOKREADER_SHOW_PICKER"] != nil {
                isPicking = true
                return
            }
            guard let value = ProcessInfo.processInfo.environment["BOOKREADER_IMPORT_FILES"] else { return }
            // Relative entries resolve inside the app's Documents, which lets a
            // physical-device run seed files without knowing the container UUID.
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            importFiles(
                value.split(separator: ":").map { entry in
                    let path = String(entry)
                    return path.hasPrefix("/") ? URL(fileURLWithPath: path) : documents.appendingPathComponent(path)
                }
            )
        }
        #endif
    }

    private func phaseLabel(_ phase: ImportUpdate.Phase) -> LocalizedStringResource {
        switch phase {
        case .copying: "Copying…"
        case .parsing: "Reading…"
        case .finished: "Added"
        case .failed: "Failed"
        }
    }

    private func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let service = sharedService
        Task { @MainActor in
            var added: [ImportUpdate] = []
            var duplicates: [ImportUpdate] = []
            var failures: [ImportUpdate] = []

            for await update in service.importBooks(from: urls) {
                switch update.phase {
                case .copying, .parsing:
                    active[update.id] = update
                case .finished:
                    active[update.id] = nil
                    if update.isDuplicate { duplicates.append(update) } else { added.append(update) }
                case .failed:
                    active[update.id] = nil
                    failures.append(update)
                }
            }

            present(added: added, duplicates: duplicates, failures: failures)
        }
    }

    private var sharedService: ImportService {
        if let service { return service }
        let created = ImportService(container: modelContext.container)
        service = created
        return created
    }

    private func present(added: [ImportUpdate], duplicates: [ImportUpdate], failures: [ImportUpdate]) {
        if failures.isEmpty {
            let title: String
            let details: [String]
            if added.isEmpty, duplicates.count == 1, let duplicate = duplicates.first {
                title = "Already in library"
                details = ["\(duplicate.fileName) is already in your library."]
            } else {
                title = "Import complete"
                var parts: [String] = []
                if !added.isEmpty { parts.append(addedText(added.count)) }
                if !duplicates.isEmpty { parts.append("\(duplicates.count) already in the library.") }
                details = [parts.joined(separator: " ")]
            }
            successToast = ImportToast(title: title, message: details.joined(separator: "\n"))
            return
        }

        if failures.count == 1, added.isEmpty, let failure = failures.first {
            failureToast = ImportToast(
                title: "Could not import \(failure.fileName)",
                message: failure.message ?? "The file could not be read."
            )
            return
        }

        var lines: [String] = []
        if !added.isEmpty { lines.append(addedText(added.count)) }
        lines.append(contentsOf: failures.map { "\($0.fileName): \($0.message ?? "The file could not be read.")" })
        failureToast = ImportToast(title: "Import complete", message: lines.joined(separator: "\n"))
    }

    private func addedText(_ count: Int) -> String {
        count == 1 ? "One book added." : "\(count) books added."
    }
}

struct ImportToast: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

/// Opens the system document picker and hands back security-scoped URLs.
private struct DocumentPicker: UIViewControllerRepresentable {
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
