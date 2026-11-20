import Testing
import SwiftUI
import UIKit
@testable import BookReader

@MainActor
private func hex(_ color: Color, style: UIUserInterfaceStyle = .dark) -> String {
    let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
    return String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
}

@MainActor
@Test func emberTokensMatchDesignSpec() {
    let c = FLXTheme.ember.colors
    let expected: [(String, Color)] = [
        ("background", c.background), ("card", c.card), ("popover", c.popover),
        ("foreground", c.foreground), ("mutedForeground", c.mutedForeground),
        ("primary", c.primary), ("primaryForeground", c.primaryForeground),
        ("secondary", c.secondary), ("secondaryForeground", c.secondaryForeground),
        ("accent", c.accent), ("accentForeground", c.accentForeground),
        ("muted", c.muted), ("input", c.input),
        ("destructive", c.destructive), ("destructiveForeground", c.destructiveForeground),
        ("border", c.border), ("ring", c.ring), ("tint", c.tint),
    ]
    let spec: [String: String] = [
        "background": "#121212", "card": "#1B1B1B", "popover": "#232323",
        "foreground": "#ECECEC", "mutedForeground": "#A5A5A0",
        "primary": "#10B981", "primaryForeground": "#000000",
        "secondary": "#F2EDDC", "secondaryForeground": "#000000",
        "accent": "#12291F", "accentForeground": "#10B981",
        "muted": "#1F1F1F", "input": "#1F1F1F",
        "destructive": "#FF6B5A", "destructiveForeground": "#000000",
        "border": "#121212", "ring": "#10B981", "tint": "#10B981",
    ]
    for (name, color) in expected {
        #expect(hex(color) == spec[name], "\(name) dark")
        #expect(hex(color, style: .light) == spec[name], "\(name) light")
    }
}

@MainActor
@Test func accentColorAssetIsEmeraldInBothAppearances() throws {
    let accent = try #require(UIColor(named: "AccentColor"))
    #expect(hex(Color(accent), style: .light) == "#10B981")
    #expect(hex(Color(accent), style: .dark) == "#10B981")
}

@MainActor
@Test func emberIsDefaultAndFlat() {
    #expect(FLXTheme.ember.radius.base == 16)
    #expect(FLXTheme.ember.radius.lg == 16)
    #expect(hex(EnvironmentValues().flxTheme.colors.background) == "#121212")
    #expect(hex(FLXTheme.ember.colors.border) == hex(FLXTheme.ember.colors.background))
}
