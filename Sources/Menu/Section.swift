import SwiftUI

struct LTLabels {
    let russian: Bool
    func callAsFunction(_ ru: String, _ en: String) -> String { russian ? ru : en }
}

struct LTSection: Identifiable {
    let id: String
    let title: String
    let experimental: Bool
    let rows: [LTRow]

    init(_ id: String, _ title: String, experimental: Bool = false,
         rows: [LTRow]) {
        self.id = id
        self.title = title
        self.experimental = experimental
        self.rows = rows
    }
}

struct LTRow: Identifiable {
    let id: String
    let title: String
    let control: AnyView?
    let options: [LTOption]
    let heading: String?

    init<V: View>(_ id: String, _ title: String, @ViewBuilder control: () -> V) {
        self.id = id
        self.title = title
        self.options = []
        self.heading = nil
        self.control = AnyView(control())
    }

    init(_ id: String, _ title: String, options: [LTOption], heading: String) {
        self.id = id
        self.title = title
        self.options = options
        self.heading = heading
        self.control = nil
    }
}
