import SwiftUI

final class LTFeedStats: ObservableObject {
    static let shared = LTFeedStats()
    @Published private var snapshot = (connected: false, checked: 0, hidden: 0)
    var connected: Bool { snapshot.connected }
    var checked: Int { snapshot.checked }
    var hidden: Int { snapshot.hidden }

    fileprivate func add(_ examined: Int, _ removed: Int) {
        snapshot = (true, checked + min(Int.max - checked, examined),
                    hidden + min(Int.max - hidden, removed))
    }
}

// Adapter drains batches on the main queue, including the initial connection.
@_cdecl("LTFeedReport")
public func reportFeed(_ checked: Int, _ hidden: Int) {
    LTFeedStats.shared.add(checked, hidden)
}
