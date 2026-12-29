import SwiftUI

struct LTLabels {
    let russian: Bool
    func callAsFunction(_ ru: String, _ en: String) -> String { russian ? ru : en }
}

struct LTSection: Identifiable {
    let id: String
    let title: String
    let icon: String
    let experimental: Bool
    let rows: [LTRow]

    init(_ id: String, _ title: String, _ icon: String, experimental: Bool = false,
         rows: [LTRow]) {
        self.id = id
        self.title = title
        self.icon = icon
        self.experimental = experimental
        self.rows = rows
    }
}

struct LTRow: Identifiable {
    let id: String
    let title: String
    let control: AnyView

    init<V: View>(_ id: String, _ title: String, @ViewBuilder control: () -> V) {
        self.id = id
        self.title = title
        self.control = AnyView(control())
    }
}

extension LTSection {
    static func filtered(_ modules: [LTSection], query: String, showAll: Bool) -> [LTSection] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return modules.compactMap { section in
            if section.experimental && !showAll { return nil }
            if term.isEmpty || section.title.localizedCaseInsensitiveContains(term) { return section }
            let rows = section.rows.filter { $0.title.localizedCaseInsensitiveContains(term) }
            guard !rows.isEmpty else { return nil }
            return LTSection(section.id, section.title, section.icon,
                             experimental: section.experimental, rows: rows)
        }
    }
}
