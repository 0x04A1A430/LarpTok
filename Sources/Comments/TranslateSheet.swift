#if canImport(Translation)
import SwiftUI
import Translation
import UIKit

@available(iOS 17.4, *)
private struct TranslationAnchor: View {
    let text: String
    let closed: () -> Void
    @State private var showing = false

    var body: some View {
        Color.clear
            .translationPresentation(isPresented: $showing, text: text)
            .onAppear { showing = true }
            .onChange(of: showing) { _, visible in
                if !visible { closed() }
            }
    }
}

@available(iOS 17.4, *)
@MainActor
@objc(LTCommentTranslationPresenter)
final class LTCommentTranslationPresenter: NSObject {
    @objc(presentFrom:text:source:)
    static func present(from parent: UIViewController, text: String, source: UIButton) {
        guard source.window != nil, parent.viewIfLoaded?.window === source.window,
              !parent.children.contains(where: { $0 is UIHostingController<TranslationAnchor> }) else { return }
        let anchor = TranslationAnchor(text: text) { [weak parent] in
            guard let host = parent?.children.first(where: { $0 is UIHostingController<TranslationAnchor> }) else { return }
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        let host = UIHostingController(rootView: anchor)
        parent.addChild(host)
        host.view.backgroundColor = .clear
        host.view.frame = source.convert(source.bounds, to: parent.view)
        host.view.isUserInteractionEnabled = false
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
    }
}
#endif
