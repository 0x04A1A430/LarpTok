import SwiftUI

struct LTCountries: View {
    let text: LTLabels
    @Binding var raw: String
    @AppStorage("larptok.feed.onlySelected") private var onlySelected = false
    @State private var query = ""

    private var selected: Set<String> { Set(raw.split(separator: "\n").map(String.init)) }
    private var names: [String: String] {
        let locale = Locale(identifier: text.russian ? "ru" : "en")
        return Dictionary(uniqueKeysWithValues: Locale.isoRegionCodes.map {
            ($0, locale.localizedString(forRegionCode: $0) ?? $0)
        })
    }

    var body: some View {
        let titles = names
        let codes = selected
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = titles.keys.filter { code in
            term.isEmpty || code.localizedCaseInsensitiveContains(term) ||
                titles[code]?.localizedCaseInsensitiveContains(term) == true
        }.sorted { (titles[$0] ?? $0) < (titles[$1] ?? $1) }

        return Form {
            Section(footer: Text(text("Пустой список отключает фильтр. Посты без кода страны остаются.",
                                      "An empty list disables this filter. Posts without a country stay visible."))) {
                Picker(text("Режим", "Mode"), selection: $onlySelected) {
                    Text(text("Скрывать", "Hide")).tag(false)
                    Text(text("Только выбранные", "Only selected")).tag(true)
                }.pickerStyle(SegmentedPickerStyle())
                TextField(text("Страна или код", "Country or code"), text: $query)
                    .disableAutocorrection(true)
            }
            Section(header: Text(text("Выбрано", "Selected") + " · " + String(codes.count))) {
                ForEach(visible, id: \.self) { code in
                    Button {
                        var updated = codes
                        if !updated.insert(code).inserted { updated.remove(code) }
                        raw = updated.sorted().joined(separator: "\n")
                    } label: {
                        HStack {
                            Text(titles[code] ?? code).foregroundColor(.primary)
                            Spacer()
                            Text(code).foregroundColor(.secondary)
                            if codes.contains(code) { Text(text("Выбрано", "Selected")).font(.caption.bold()) }
                        }
                    }
                }
            }
        }
        .navigationTitle(text("Страны", "Countries"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
