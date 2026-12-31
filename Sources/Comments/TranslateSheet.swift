#if canImport(Translation)
import SwiftUI
import Translation
import UIKit

@available(iOS 18.0, *)
private struct LTInlineTranslationTask: View {
    let text: String
    let finish: (String?) -> Void

    var body: some View {
        Color.clear
            .translationTask(source: nil, target: nil) { session in
                do {
                    let response = try await session.translate(text)
                    await MainActor.run { finish(response.targetText) }
                } catch {
                    await MainActor.run { finish(nil) }
                }
            }
    }
}

@available(iOS 18.0, *)
@MainActor
private func ltPresentTranslationTask(_ text: String, from parent: UIViewController,
                                      completion: @escaping (String?) -> Void) {
    guard let root = parent.viewIfLoaded, root.window != nil else {
        completion(nil)
        return
    }
    var hostRef: UIHostingController<LTInlineTranslationTask>?
    let finish: (String?) -> Void = { [weak parent] result in
        if let host = hostRef {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        hostRef = nil
        completion(result)
        _ = parent
    }
    let host = UIHostingController(rootView: LTInlineTranslationTask(text: text, finish: finish))
    hostRef = host
    host.view.backgroundColor = .clear
    host.view.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
    host.view.alpha = 0.01
    host.view.isUserInteractionEnabled = false
    parent.addChild(host)
    root.addSubview(host.view)
    host.didMove(toParent: parent)
}

@available(iOS 17.4, *)
@MainActor
@objc(LTCommentTranslationPresenter)
final class LTCommentTranslationPresenter: NSObject {
    @objc(translateText:from:completion:)
    static func translate(_ text: String, from parent: UIViewController, completion: @escaping (String?) -> Void) {
        if #available(iOS 18.0, *) {
            ltPresentTranslationTask(text, from: parent, completion: completion)
        } else {
            completion(nil)
        }
    }
}
#endif
