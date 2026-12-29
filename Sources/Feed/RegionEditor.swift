import SwiftUI

struct LTRegionEditor: View {
    let text: LTLabels
    @AppStorage("larptok.region.mode") private var mode = "off"
    @AppStorage("larptok.region.country") private var country = "US"
    @State private var confirmation: Confirmation?
    @State private var status: (available: Int, reads: Int, changes: Int)?

    private enum Confirmation: String, Identifiable {
        case ru, full
        var id: String { rawValue }
    }

    private func query() {
        NotificationCenter.default.post(name: Notification.Name("LTRegionQuery"), object: nil)
    }

    private func apply(_ next: String, _ code: String) {
        guard next != mode || code != country else { return }
        guard next != "ru" || code != "RU" else { return }
        guard mode != "ru" || next == "off" || next == "ru" else { return }
        mode = next
        country = code
        status = nil
        NotificationCenter.default.post(name: Notification.Name("LTRegionChanged"), object: nil)
    }

    private func toggle(_ key: String, _ title: String) -> some View {
        Toggle(title, isOn: Binding(get: { mode == key }, set: { enabled in
            if enabled, let request = Confirmation(rawValue: key) {
                confirmation = request
            } else {
                apply(enabled ? key : "off", country)
            }
        }))
    }

    private var guidance: String {
        if mode == "ru" {
            return text("Чтобы выбрать другой режим, выключите режим для России.",
                        "Turn off Russia mode to choose another mode.")
        }
        if country == "RU" {
            return text("Режим для России доступен при выборе другой страны.",
                        "Choose a different country to use Russia mode.")
        }
        return text("Сначала попробуйте базовый режим. Одновременно действует один режим.",
                    "Try basic mode first. Only one mode can be active at a time.")
    }

    private func metric(_ label: String, _ value: Int) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(String(value)).monospacedDigit().foregroundColor(.secondary)
        }
    }

    var body: some View {
        Section(footer: Text(guidance)) {
            NavigationLink(destination: LTRegionCountries(text: text, selected: country, excludeRU: mode == "ru") {
                apply(mode, $0)
            }) {
                HStack {
                    Text(text("Страна", "Country"))
                    Spacer()
                    Text(LTCountry.list(text).first { $0.id == country }?.name ?? country)
                        .foregroundColor(.secondary).multilineTextAlignment(.trailing)
                }
            }
            toggle("ru", text("Для России", "Russia mode")).disabled(country == "RU" && mode != "ru")
            toggle("basic", text("Базовый режим", "Basic mode")).disabled(mode == "ru")
            toggle("full", text("Полный режим", "Full mode")).disabled(mode == "ru")
            Button(text("Сбросить настройки региона", "Reset region settings")) {
                apply("off", "US")
            }.disabled(mode == "off" && country == "US")
        }
        .alert(item: $confirmation) { request in
            let title = request == .ru ? text("Включить режим для России?", "Enable Russia mode?")
                                       : text("Включить полный режим?", "Enable full mode?")
            let message = request == .ru
                ? text("Регион RU будет заменён на \(country). Остальные режимы станут недоступны.",
                       "RU will be replaced with \(country). Other modes will be unavailable.")
                : text("Используйте полный режим только если базовая смена региона не помогла.",
                       "Use full mode only if basic region switching did not work.")
            return Alert(title: Text(title), message: Text(message),
                         primaryButton: .default(Text(text("Включить", "Enable"))) { apply(request.rawValue, country) },
                         secondaryButton: .cancel(Text(text("Отмена", "Cancel"))))
        }
        Section(header: LTSectionHeading(title: text("Проверка на устройстве", "On-device status")),
                footer: Text(text("Счётчики с последнего изменения. Локальные замены не подтверждают доступ к серверу.",
                                  "Counts since the last change. Local changes do not confirm server access."))) {
            if let status = status {
                if status.available == 0 {
                    Text(text("Методы региона не найдены", "No region methods found")).foregroundColor(.secondary)
                }
                metric(text("Подключено методов", "Connected methods"), status.available)
                metric(text("Чтений региона", "Region reads"), status.reads)
                metric(text("Локальных замен", "Local replacements"), status.changes)
            } else {
                Text(text("Нет данных", "No data")).foregroundColor(.secondary)
            }
            Button(text("Обновить", "Refresh")) { query() }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("LTRegionStatus"))) { note in
            guard let data = note.userInfo, let available = data["available"] as? Int,
                  let reads = data["reads"] as? Int, let changes = data["changes"] as? Int else { return }
            status = (available, reads, changes)
        }
        .onAppear { DispatchQueue.main.async { query() } }
    }
}

private struct LTRegionCountries: View {
    let text: LTLabels
    let selected: String
    let excludeRU: Bool
    let choose: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let countries = LTCountry.list(text).filter {
            $0.id.count == 2 && (!excludeRU || $0.id != "RU") && $0.matches(term)
        }
        return List {
            if countries.isEmpty {
                Text(text("Ничего не найдено", "No matches")).foregroundColor(.secondary)
            }
            ForEach(countries) { item in
                Button {
                    choose(item.id)
                    dismiss()
                } label: {
                    HStack {
                        Text(ltLabel: item.id, match: term).font(.subheadline.monospaced()).foregroundColor(.secondary)
                        Text(ltLabel: item.name, match: term).foregroundColor(.primary)
                        Spacer()
                        if selected == item.id { Text(text("Выбрано", "Selected")).font(.footnote.weight(.medium)) }
                    }.contentShape(Rectangle())
                }.accessibilityAddTraits(selected == item.id ? .isSelected : [])
            }
        }
        .searchable(text: $query, prompt: Text(text("Страна или код", "Country or code")))
        .navigationTitle(text("Страна", "Country"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
