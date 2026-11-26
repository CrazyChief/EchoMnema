import SwiftUI

public extension FLXColorTokens {
    /// Default canvas token for previews and non-themed contexts.
    /// Views read `theme.colors.background`.
    static let background: Color = FLXTheme.default.colors.background
}
