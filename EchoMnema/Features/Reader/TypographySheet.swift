import Foundation
import SwiftUI

/// Reading typography for one book. Sliders only move the preview until the
/// finger lifts, so the chapter never re-lays out on every tick.
struct TypographySheet: View {
    @Environment(\.flxTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    let previewText: String
    let onCommit: (CGFloat, CGFloat, FLXReadingFont) -> Void

    @State private var size: Double
    @State private var lineHeight: Double
    @State private var family: FLXReadingFont

    init(
        size: CGFloat,
        lineHeight: CGFloat,
        family: FLXReadingFont,
        previewText: String,
        onCommit: @escaping (CGFloat, CGFloat, FLXReadingFont) -> Void
    ) {
        self.previewText = previewText
        self.onCommit = onCommit
        _size = State(initialValue: Double(size))
        _lineHeight = State(initialValue: Double(lineHeight))
        _family = State(initialValue: family)
    }

    var body: some View {
        VStack(spacing: FLXSpacing.none) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: FLXSpacing.xl) {
                    preview
                    sizeControl
                    lineHeightControl
                    fontControl
                }
                .padding(FLXSpacing.xl)
            }
            footer
        }
        .background(theme.colors.background.ignoresSafeArea())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: FLXSpacing.xs) {
            Text("Reading type")
                .flxFont(.title2, weight: .semibold)
                .foregroundStyle(theme.colors.foreground)
                .accessibilityAddTraits(.isHeader)
            Text("Only this book changes.")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(FLXSpacing.xl)
    }

    private var preview: some View {
        Text(previewText)
            .flxReading(size: CGFloat(size), family: family, lineHeight: CGFloat(lineHeight))
            .foregroundStyle(theme.colors.foreground)
            .padding(FLXSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                theme.colors.card,
                in: RoundedRectangle(cornerRadius: theme.radius.lg, style: .continuous)
            )
            .accessibilityLabel("Typography preview")
    }

    private var sizeControl: some View {
        control("Size", value: "\(Int(size)) pt") {
            FLXSlider(
                "Text size",
                value: $size,
                in: Double(FLXReading.minSize)...Double(FLXReading.maxSize),
                step: 1,
                onEditingChanged: commitWhenDone
            )
        }
    }

    private var lineHeightControl: some View {
        control("Line height", value: String(format: "%.2f×", lineHeight)) {
            FLXSlider(
                "Line height",
                value: $lineHeight,
                in: Double(FLXReading.minLineHeight)...Double(FLXReading.maxLineHeight),
                step: 0.05,
                onEditingChanged: commitWhenDone
            )
        }
    }

    private var fontControl: some View {
        HStack(spacing: FLXSpacing.md) {
            Text("Font")
                .flxFont(.subheadline)
                .foregroundStyle(theme.colors.foreground)
            Spacer(minLength: FLXSpacing.md)
            FLXPicker(selection: $family) {
                ForEach(FLXReadingFont.allCases) { font in
                    Text(font.title).tag(font)
                }
            } label: {
                Text(family.title)
                    .flxFont(.body)
                    .foregroundStyle(theme.colors.foreground)
                    .padding(.horizontal, FLXSpacing.md)
                    .padding(.vertical, FLXSpacing.md)
                    .background(
                        theme.colors.card,
                        in: RoundedRectangle(cornerRadius: theme.radius.md, style: .continuous)
                    )
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Font family")
        }
        .onChange(of: family) { _, _ in commit() }
    }

    private var footer: some View {
        FLXButton("Done", variant: .primary) {
            commit()
            dismiss()
        }
        .padding(FLXSpacing.xl)
    }

    private func control<Slider: View>(
        _ title: LocalizedStringKey,
        value: String,
        @ViewBuilder slider: () -> Slider
    ) -> some View {
        VStack(alignment: .leading, spacing: FLXSpacing.sm) {
            HStack {
                Text(title)
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.foreground)
                Spacer(minLength: FLXSpacing.md)
                Text(value)
                    .flxFont(.subheadline)
                    .foregroundStyle(theme.colors.mutedForeground)
                    .monospacedDigit()
            }
            slider()
        }
    }

    private func commitWhenDone(_ editing: Bool) {
        if !editing { commit() }
    }

    private func commit() {
        onCommit(CGFloat(size), CGFloat(lineHeight), family)
    }
}
