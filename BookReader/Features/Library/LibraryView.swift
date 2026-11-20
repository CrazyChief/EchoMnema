import SwiftUI
import UniformTypeIdentifiers

/// Placeholder for T017. The push target proves this tab owns its own back stack.
struct LibraryView: View {
    @Environment(\.flxTheme) private var theme
    @State private var isImportingPDF = false
    @State private var importToast: ImportToast?

    private struct ImportToast: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    var body: some View {
        VStack(spacing: FLXSpacing.xl) {
            FLXEmpty {
                FLXEmptyHeader {
                    FLXEmptyMedia(variant: .icon) {
                        Image(systemName: "books.vertical")
                    }
                    FLXEmptyTitle("No books yet")
                    FLXEmptyDescription("Import an EPUB, TXT, FB2 or PDF to start listening.")
                }
            }

            FLXButton("Import PDF", systemImage: "square.and.arrow.down") {
                isImportingPDF = true
            }

            NavigationLink("Preview library detail") {
                Text("Library detail")
                    .flxFont(.body)
                    .foregroundStyle(theme.colors.foreground)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.colors.background.ignoresSafeArea())
                    .navigationTitle("Library detail")
            }
            .flxFont(.body)
        }
        .padding(FLXSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Library")
        .fileImporter(isPresented: $isImportingPDF, allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url):
                importPDF(at: url)
            case .failure(let error):
                importToast = ImportToast(title: "Import failed", message: error.localizedDescription)
            }
        }
        .flxToast(
            item: $importToast,
            duration: .seconds(10),
            title: { $0.title },
            message: { "\($0.message)" }
        )
        #if DEBUG
        // Lets a UI test drive the same path as the picker without tapping Files.
        .task {
            guard let path = ProcessInfo.processInfo.environment["BOOKREADER_IMPORT_PDF"] else { return }
            importPDF(at: URL(fileURLWithPath: path))
        }
        #endif
    }

    private func importPDF(at url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        Task.detached(priority: .userInitiated) {
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            let result: Result<(name: String, sentences: Int), Error>
            do {
                let data = try Data(contentsOf: url)
                let document = try PdfImporter.parse(
                    data: data,
                    bookID: UUID(),
                    fallbackTitle: url.deletingPathExtension().lastPathComponent
                )
                result = .success((url.lastPathComponent, document.totalSentences))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                switch result {
                case .success(let imported):
                    importToast = ImportToast(
                        title: "Imported \(imported.name)",
                        message: "\(imported.sentences) sentences"
                    )
                case .failure(let error):
                    importToast = ImportToast(
                        title: "Could not import \(url.lastPathComponent)",
                        message: error.localizedDescription
                    )
                }
            }
        }
    }
}
