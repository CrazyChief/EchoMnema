import SwiftData
import SwiftUI

/// Download, verify, activate and delete on-device models. Compatible models
/// come first; "Show all" reveals the ones this iPhone cannot fit and says why.
struct ModelManagerView: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.modelContext) private var modelContext
    @State private var registry: ModelRegistry?
    @State private var loadError: String?
    @State private var pendingDownload: ModelEntry?
    @State private var pendingDelete: ModelEntry?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let registry {
                content(registry)
            } else if let loadError {
                FLXEmpty {
                    FLXEmptyHeader {
                        FLXEmptyMedia(variant: .icon) {
                            Image(systemName: "exclamationmark.triangle")
                        }
                        FLXEmptyTitle("Models unavailable")
                        FLXEmptyDescription(loadError)
                    }
                }
                .padding(FLXSpacing.xl)
            } else {
                FLXProgressView("Loading models")
                    .padding(FLXSpacing.xl)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.background.ignoresSafeArea())
        .navigationTitle("Models")
        .task {
            guard registry == nil else { return }
            do {
                guard let url = Bundle.main.url(forResource: "models", withExtension: "json") else {
                    throw ModelManifest.ManifestError.invalid("The model manifest is missing from the app.")
                }
                registry = ModelRegistry(manifest: try ModelManifest.load(from: url), context: modelContext)
            } catch {
                loadError = error.localizedDescription
            }
        }
        .flxSheet(item: $pendingDownload) { model in
            ModelLicenseSheet(model: model) {
                pendingDownload = nil
                registry?.startDownload(model.id)
            }
        }
        .flxSheet(item: $pendingDelete) { model in
            if let registry {
                ModelDeleteSheet(
                    model: model,
                    registry: registry,
                    onConfirm: { replacement in
                        delete(model, replacingWith: replacement, in: registry)
                        pendingDelete = nil
                    },
                    onCancel: { pendingDelete = nil }
                )
            }
        }
        .alert("Couldn't update models", isPresented: errorPresented) {
            Button("Close", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func content(_ registry: ModelRegistry) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.lg) {
                HStack(spacing: FLXSpacing.md) {
                    Text("On this iPhone")
                        .flxFont(.headline)
                        .foregroundStyle(theme.colors.foreground)
                    Spacer(minLength: FLXSpacing.lg)
                    FLXToggle("Show all", isOn: Binding(
                        get: { registry.showsAll },
                        set: { registry.showsAll = $0 }
                    ))
                }
                if registry.showsAll {
                    Text("Models above this iPhone's \(registry.deviceRAMClass) GB RAM class are shown for transparency. They are marked and cannot be downloaded: iOS would not give the app enough memory to run them.")
                        .flxFont(.footnote)
                        .foregroundStyle(theme.colors.mutedForeground)
                }
                FLXItemGroup {
                    ForEach(registry.visibleRows) { row in
                        modelRow(row, registry: registry)
                    }
                }
                .flxItemTitleStyle(FLXWrappingItemTitleStyle())
            }
            .padding(FLXSpacing.xl)
        }
    }

    private func modelRow(_ row: ModelRegistry.Row, registry: ModelRegistry) -> some View {
        let model = row.model
        return FLXItem(variant: .muted) {
            FLXItemContent {
                FLXItemTitle(model.displayName)
                Text(descriptor(row, registry: registry))
                    .flxFont(.footnote)
                    .foregroundStyle(theme.colors.mutedForeground)
                status(row, registry: registry)
            }
            FLXItemActions {
                actions(row, registry: registry)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func descriptor(_ row: ModelRegistry.Row, registry: ModelRegistry) -> String {
        var parts = [
            row.model.kind.label,
            Self.bytes(row.model.bytes),
            "\(row.model.ramClass) GB RAM",
        ]
        if !row.isCompatible {
            parts.append("this iPhone: \(registry.deviceRAMClass) GB")
        }
        if row.isActive {
            parts.append("Active")
        } else if row.installed != nil {
            parts.append("Installed")
        }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private func status(_ row: ModelRegistry.Row, registry: ModelRegistry) -> some View {
        switch row.phase {
        case .downloading(let fraction):
            FLXProgressView(value: fraction) {
                Text("Downloading \(Int((fraction * 100).rounded()))%")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
            } currentValueLabel: {
                Text("\(Self.bytes(Int64(Double(row.model.bytes) * fraction))) of \(Self.bytes(row.model.bytes))")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
        case .verifying:
            FLXProgressView("Verifying checksum")
        case .failed(let message):
            Text(message)
                .flxFont(.caption)
                .foregroundStyle(theme.colors.destructive)
        case .idle:
            if row.installed == nil, row.canResume {
                Text("Download paused. Resume to continue.")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
            } else if !row.isCompatible {
                Text("Not offered on this iPhone.")
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.mutedForeground)
            }
        }
    }

    @ViewBuilder
    private func actions(_ row: ModelRegistry.Row, registry: ModelRegistry) -> some View {
        let model = row.model
        switch row.phase {
        case .downloading:
            FLXButton("Cancel", variant: .ghost) { registry.cancelDownload(model.id) }
        case .verifying:
            EmptyView()
        case .failed:
            FLXButton("Retry", variant: .secondary) { registry.retry(model.id) }
        case .idle:
            if row.installed != nil {
                if !row.isActive {
                    FLXButton("Activate", variant: .secondary) {
                        do { try registry.setActive(model.id) } catch { errorMessage = error.localizedDescription }
                    }
                }
                Button(role: .destructive) {
                    pendingDelete = model
                } label: {
                    actionIcon("trash")
                }
                .accessibilityLabel("Delete \(model.displayName)")
            } else if row.canResume {
                FLXButton("Resume", variant: .secondary) { registry.startDownload(model.id) }
            } else if row.isCompatible {
                FLXButton("Download", variant: .secondary) { pendingDownload = model }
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

    private func delete(_ model: ModelEntry, replacingWith replacement: ModelEntry?, in registry: ModelRegistry) {
        do {
            try registry.delete(model.id, replacingActiveWith: replacement?.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    static func bytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

private struct ModelLicenseSheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let model: ModelEntry
    let onDownload: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.xl) {
                Text(model.displayName)
                    .flxFont(.title2)
                    .foregroundStyle(theme.colors.foreground)
                Text("\(model.kind.label) · \(ModelManagerView.bytes(model.bytes)) · needs \(model.ramClass) GB RAM")
                    .flxFont(.body)
                    .foregroundStyle(theme.colors.mutedForeground)
                VStack(alignment: .leading, spacing: FLXSpacing.sm) {
                    Text("Licence")
                        .flxFont(.headline)
                        .foregroundStyle(theme.colors.foreground)
                    Text("This model is released under \(model.license). Read the licence before downloading.")
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.foreground)
                    Link("Open licence", destination: model.licenseURL)
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.tint)
                }
                FLXButton("Download model", action: onDownload)
                FLXButton("Cancel", variant: .ghost) { dismiss() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(FLXSpacing.xl)
        }
        .background(theme.colors.background.ignoresSafeArea())
    }
}

private struct ModelDeleteSheet: View {
    @Environment(\.flxTheme) private var theme
    let model: ModelEntry
    let registry: ModelRegistry
    let onConfirm: (ModelEntry?) -> Void
    let onCancel: () -> Void

    private var isActive: Bool {
        registry.isActive(model)
    }

    private var replacements: [ModelEntry] {
        registry.replacementCandidates(for: model)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FLXSpacing.lg) {
                Text("Delete \(model.displayName)?")
                    .flxFont(.title2)
                    .foregroundStyle(theme.colors.foreground)
                if isActive {
                    Text("This model is active. Narration or translation will stop until a replacement is installed. Choose the model to use instead.")
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.foreground)
                    if replacements.isEmpty {
                        Text("No other compatible model is available. Download one first, then delete this model.")
                            .flxFont(.footnote)
                            .foregroundStyle(theme.colors.mutedForeground)
                    } else {
                        FLXItemGroup {
                            ForEach(replacements) { candidate in
                                FLXItem(variant: .muted) {
                                    FLXItemContent {
                                        FLXItemTitle(candidate.displayName)
                                        FLXItemDescription(candidateDescription(candidate))
                                    }
                                    FLXItemActions {
                                        FLXButton("Use instead", variant: .secondary) {
                                            onConfirm(candidate)
                                        }
                                    }
                                }
                            }
                        }
                        .flxItemTitleStyle(FLXWrappingItemTitleStyle())
                    }
                } else {
                    Text("\(ModelManagerView.bytes(model.bytes)) will be removed from this iPhone. The active model is unchanged.")
                        .flxFont(.body)
                        .foregroundStyle(theme.colors.foreground)
                    FLXButton("Delete model", role: .destructive) {
                        onConfirm(nil)
                    }
                }
                FLXButton("Cancel", variant: .ghost, action: onCancel)
                    .accessibilityLabel("Cancel deletion")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(FLXSpacing.xl)
        }
        .background(theme.colors.background.ignoresSafeArea())
    }

    private func candidateDescription(_ candidate: ModelEntry) -> String {
        let installed = registry.installedRow(candidate.id) != nil ? "installed" : "will download"
        return "\(ModelManagerView.bytes(candidate.bytes)) · \(installed)"
    }
}
