import SwiftUI

struct LTOption: Identifiable {
    let id: String
    let title: String

    init(_ key: String, _ title: String) {
        self.id = key
        self.title = title
    }
}

private struct LTOptionSwitch: View {
    let option: LTOption
    @AppStorage private var active: Bool

    init(option: LTOption) {
        self.option = option
        _active = AppStorage(wrappedValue: option.id == "tabs.labels", "larptok." + option.id)
    }

    var body: some View {
        Toggle(option.title, isOn: $active)
            .onChange(of: active) { _ in
                NotificationCenter.default.post(name: Notification.Name("LTOptionChanged"), object: option.id)
            }
    }
}

extension LTRow {
    static func options(_ id: String, _ title: String, _ icon: String, _ choices: [LTOption]) -> LTRow {
        let search = ([title] + choices.map(\.title)).joined(separator: " ")
        return LTRow(id, search) {
            NavigationLink(destination: Form {
                ForEach(choices) { option in LTOptionSwitch(option: option) }
            }.navigationTitle(title).navigationBarTitleDisplayMode(.inline)) {
                Label(title, systemImage: icon)
            }
        }
    }
}
