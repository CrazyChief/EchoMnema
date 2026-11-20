import Testing
import SwiftUI
@testable import BookReader

@MainActor
private func renderShadows(_ level: FLXShadowLevel) throws -> Data {
    let sheet = RoundedRectangle(cornerRadius: FLXTheme.ember.radius.md)
        .fill(FLXTheme.ember.colors.primary)
        .frame(width: 80, height: 40)
        .flxShadow(level)
        .padding(40)
        .background(FLXTheme.ember.colors.background)
        .flxTheme(.ember)

    let renderer = ImageRenderer(content: sheet)
    renderer.scale = 1
    let image = try #require(renderer.cgImage)
    return try #require(image.dataProvider?.data) as Data
}

@MainActor
@Test func shadowLevelsAreVisuallyDistinct() throws {
    let levels: [FLXShadowLevel] = [.none, .soft, .glow, .glowStrong]
    let renders = try levels.map(renderShadows)

    for i in renders.indices {
        for j in renders.indices where j > i {
            #expect(renders[i] != renders[j], "\(levels[i]) renders identically to \(levels[j])")
        }
    }
}
