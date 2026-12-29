import SwiftUI

struct LTCountries: View {
    let text: LTLabels
    @Binding var raw: String
    @AppStorage("larptok.feed.onlySelected") private var onlySelected = false
    @State private var query = ""

    private var selected: Set<String> { Set(raw.split(separator: "\n").map(String.init)) }
    @State private var selectedOnly = false
    private struct Country: Identifiable {
        let id: String
        let name: String
    }

    private static let russian = localized("ru")
    private static let english = localized("en")

    private static func localized(_ language: String) -> [Country] {
        let locale = Locale(identifier: language)
        return Locale.isoRegionCodes.map {
            Country(id: $0, name: locale.localizedString(forRegionCode: $0) ?? $0)
        }.sorted { $0.name.compare($1.name, options: .caseInsensitive, locale: locale) == .orderedAscending }
    }

    var body: some View {
        let titles = text.russian ? Self.russian : Self.english
        let codes = selected
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = titles.filter { country in
            (!selectedOnly || codes.contains(country.id)) &&
            (term.isEmpty || country.id.localizedCaseInsensitiveContains(term) ||
             country.name.localizedCaseInsensitiveContains(term))
        }

        return Form {
            Section(header: LTSectionHeading(title: text("Режим фильтра", "Filter mode")),
                    footer: Text(text("Пустой список отключает фильтр. Посты без кода страны остаются.",
                                      "An empty list disables this filter. Posts without a country stay visible."))) {
                Picker(text("Режим", "Mode"), selection: $onlySelected) {
                    Text(text("Скрывать", "Hide")).tag(false)
                    Text(text("Только выбранные", "Only selected")).tag(true)
                }.pickerStyle(SegmentedPickerStyle())
                TextField(text("Страна или код", "Country or code"), text: $query)
                    .disableAutocorrection(true)
            }
            Section(header: LTSectionHeading(title: text("Выбрано", "Selected") + " · " + String(codes.count))) {
                Toggle(text("Показать выбранные", "Show selected only"), isOn: $selectedOnly)
                if visible.isEmpty {
                    Text(text("Ничего не найдено", "No matches")).foregroundColor(.secondary)
                    Button(text("Показать все страны", "Show all countries")) {
                        query = ""
                        selectedOnly = false
                    }
                }
                ForEach(visible) { country in
                    let code = country.id
                    Button {
                        var updated = codes
                        if !updated.insert(code).inserted { updated.remove(code) }
                        raw = updated.sorted().joined(separator: "\n")
                    } label: {
                        HStack(spacing: 12) {
                            Text(ltLabel: code, match: term)
                                .font(.subheadline.monospaced().weight(.medium))
                                .foregroundColor(.secondary)
                                .fixedSize()
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ltLabel: country.name, match: term)
                                    .foregroundColor(.primary)
                                    .fixedSize(horizontal: false, vertical: true)
                                if codes.contains(code) {
                                    Text(text("Выбрано", "Selected")).font(.footnote.weight(.medium))
                                }
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(codes.contains(code) ? .isSelected : [])
                }
            }
        }
        .onDisappear(perform: ltFeedRulesChanged)
        .navigationTitle(text("Страны", "Countries"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
