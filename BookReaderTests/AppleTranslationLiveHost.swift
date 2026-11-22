#if !targetEnvironment(simulator)
import SwiftUI
import UIKit
@testable import BookReader

/// Hosts Apple's `TranslationSession` in a real window for device tests:
/// the framework only runs while a SwiftUI `.translationTask` host is on screen.
@available(iOS 18.0, *)
@MainActor
struct AppleTranslationLiveHostView: View {
    @ObservedObject var engine: AppleTranslationEngine

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .appleTranslationHost(engine)
    }
}

@available(iOS 18.0, *)
@MainActor
final class AppleTranslationLiveHost {
    private let window: UIWindow
    private let controller: UIHostingController<AppleTranslationLiveHostView>

    init(engine: AppleTranslationEngine) {
        controller = UIHostingController(rootView: AppleTranslationLiveHostView(engine: engine))
        window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = controller
        window.windowLevel = .alert + 1
        window.makeKeyAndVisible()
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }
}
#endif
