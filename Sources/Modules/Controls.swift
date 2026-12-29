import SwiftUI

struct LTOption: Identifiable {
    let id: String
    let title: String
    let note: String?

    init(_ key: String, _ title: String, note: String? = nil) {
        self.id = key
        self.title = title
        self.note = note
    }
}

struct LTOptionSwitch: View {
    let option: LTOption
    @AppStorage private var active: Bool

    init(option: LTOption) {
        self.option = option
        _active = AppStorage(wrappedValue: option.id == "tabs.labels", "larptok." + option.id)
    }

    var body: some View {
        Toggle(isOn: $active) {
            VStack(alignment: .leading, spacing: 3) {
                Text(option.title)
                if let note = option.note {
                    Text(note).font(.footnote).foregroundColor(.secondary)
                }
            }
        }.onChange(of: active) { _ in
            NotificationCenter.default.post(name: Notification.Name("LTOptionChanged"), object: option.id)
        }
    }
}

extension LTRow {
    static func options(_ id: String, _ title: String, _ choices: [LTOption]) -> LTRow {
        let search = ([title] + choices.map(\.title)).joined(separator: " ")
        return LTRow(id, search, options: choices, heading: title)
    }
}
