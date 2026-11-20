import SwiftUI

/// Honest placeholder for a book without an embedded cover: a deterministic
/// emerald-to-charcoal field derived from the title, never a fake publisher image.
struct CoverPlaceholder: View {
    @Environment(\.flxTheme) private var theme

    let title: String
    /// Reserve the bottom-trailing corner when a progress ring or badge sits there.
    var reservesBadgeSpace = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: [topColor, bottomColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(alignment: .leading, spacing: FLXSpacing.none) {
                // Serif is the brand's editorial voice; the cover is a generated
                // graphic, so the reading serif applies without a hand-set size.
                Text(initials)
                    .font(Font.system(.title, design: .serif, weight: .semibold))
                    .foregroundStyle(theme.colors.primary)
                Spacer(minLength: FLXSpacing.sm)
                Text(title)
                    .flxFont(.caption)
                    .foregroundStyle(theme.colors.secondary)
                    .lineLimit(3)
                    .padding(.trailing, reservesBadgeSpace ? FLXSpacing.xxxl : FLXSpacing.none)
            }
            .padding(FLXSpacing.md)
        }
    }

    // MARK: Deterministic identity

    static func initials(for title: String) -> String {
        let words = title.split { $0.isWhitespace || $0.isPunctuation }
        if let first = words.first?.first {
            if words.count > 1, let second = words.dropFirst().first?.first {
                return "\(first)\(second)".uppercased()
            }
            return String(first).uppercased()
        }
        return "?"
    }

    /// Emerald→teal hue band (≈137°–173°); the gradient falls towards charcoal.
    static func hue(for title: String) -> Double {
        0.38 + 0.10 * fraction(for: title)
    }

    /// FNV-1a, not `hashValue`: the placeholder must survive relaunches.
    static func stableHash(_ value: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return hash
    }

    private static func fraction(for title: String) -> Double {
        Double(stableHash(title) % 10_000) / 10_000
    }

    private var initials: String { Self.initials(for: title) }

    private var topColor: Color {
        let t = Self.fraction(for: title)
        return Color(
            hue: Self.hue(for: title),
            saturation: 0.55 - 0.20 * t,
            brightness: 0.16 + 0.12 * t
        )
    }

    private var bottomColor: Color {
        Color(hue: Self.hue(for: title), saturation: 0.12, brightness: 0.08)
    }
}
