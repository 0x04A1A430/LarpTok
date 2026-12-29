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

extension Text {
    init(ltLabel label: String, match: String) {
        guard !match.isEmpty, let range = label.range(of: match, options: [.caseInsensitive, .diacriticInsensitive],
                                                     locale: .current) else {
            self = Text(verbatim: label)
            return
        }
        self = Text(verbatim: String(label[..<range.lowerBound]))
            + Text(verbatim: String(label[range])).bold().underline()
            + Text(verbatim: String(label[range.upperBound...]))
    }
}

struct LTOptionSwitch: View {
    let option: LTOption
    let match: String
    @AppStorage private var active: Bool

    init(option: LTOption, match: String = "") {
        self.option = option
        self.match = match
        let key = "larptok." + option.id
        let fallback = option.id == "tabs.labels" || option.id == "feed.ads"
        _active = AppStorage(wrappedValue: UserDefaults.standard.object(forKey: key) as? Bool ?? fallback, key)
    }

    var body: some View {
        let available = option.id != "story.noReport" || UserDefaults.standard.bool(forKey: "larptok.story.reportAvailable")
        Toggle(isOn: Binding(get: { available && active }, set: { value in
            active = value
            NotificationCenter.default.post(name: Notification.Name("LTOptionChanged"), object: option.id)
        })) {
            VStack(alignment: .leading, spacing: 5) {
                Text(ltLabel: option.title, match: match).font(.body)
                if let note = option.note {
                    Text(ltLabel: note, match: match)
                        .font(.footnote).foregroundColor(.secondary).lineSpacing(2)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(!available)
        .padding(.vertical, option.note == nil ? 4 : 7)
    }
}

extension LTRow {
    static func options(_ id: String, _ title: String, _ choices: [LTOption]) -> LTRow {
        let search = ([title] + choices.map(\.title)).joined(separator: " ")
        return LTRow(id, search, options: choices, heading: title)
    }
}
