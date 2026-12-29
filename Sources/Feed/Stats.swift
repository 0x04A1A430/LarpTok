import SwiftUI

final class LTFeedStats: ObservableObject {
    static let shared = LTFeedStats()
    @Published var connected = false
    @Published var checked = 0
    @Published var hidden = 0
}

@_cdecl("LTFeedReport")
public func reportFeed(_ checked: Int, _ hidden: Int) {
    DispatchQueue.main.async {
        let stats = LTFeedStats.shared
        stats.connected = true
        stats.checked += checked
        stats.hidden += hidden
    }
}
