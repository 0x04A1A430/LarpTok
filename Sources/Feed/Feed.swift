import SwiftUI

enum LTFeed {
    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Фильтры ленты", "Feed filters")
        return LTSection("feed", text("Лента", "Feed"), "play.rectangle", rows: [
            LTRow("filters", title + text(" слова авторы страны лайки просмотры фото эфиры",
                                          " words authors countries likes views photos live")) {
                NavigationLink(destination: LTFeedSettings(text: text)) {
                    Label(title, systemImage: "line.horizontal.3.decrease.circle")
                }
            }
        ])
    }
}

private struct LTFeedSettings: View {
    let text: LTLabels
    @AppStorage("larptok.feed.enabled") private var enabled = false
    @AppStorage("larptok.feed.photos") private var photos = false
    @AppStorage("larptok.feed.live") private var live = false
    @AppStorage("larptok.feed.words") private var words = ""
    @AppStorage("larptok.feed.authors") private var authors = ""
    @AppStorage("larptok.feed.likes") private var likes = 0
    @AppStorage("larptok.feed.views") private var views = 0
    @AppStorage("larptok.feed.countries") private var countries = ""
    @ObservedObject private var stats = LTFeedStats.shared

    var body: some View {
        Form {
            Section(footer: Text(text("Правила применяются к новым загрузкам ленты.",
                                      "Rules apply to newly loaded posts."))) {
                Toggle(text("Включить фильтры", "Enable filters"), isOn: $enabled)
            }
            Section(header: Text(text("Скрывать", "Hide"))) {
                Toggle(text("Фотопосты", "Photo posts"), isOn: $photos)
                Toggle(text("Прямые эфиры", "Live streams"), isOn: $live)
                terms(text("Слова в подписи", "Caption keywords"), $words)
                terms(text("Авторы", "Authors"), $authors, authorsOnly: true)
                NavigationLink(destination: LTCountries(text: text, raw: $countries)) {
                    Text(text("Страны", "Countries"))
                    Spacer()
                    Text(String(countries.split(separator: "\n").count)).foregroundColor(.secondary)
                }
            }
            Section(header: Text(text("Минимум", "Minimum")),
                    footer: Text(text("0 отключает порог. Посты без статистики остаются.",
                                      "Zero disables a threshold. Missing counts are ignored."))) {
                threshold(text("Лайки", "Likes"), $likes)
                threshold(text("Просмотры", "Views"), $views)
            }
            Section(header: Text(text("За сеанс", "This session"))) {
                if stats.connected {
                    Text(text("Проверено", "Checked") + " · " + String(stats.checked))
                    Text(text("Скрыто", "Hidden") + " · " + String(stats.hidden))
                } else {
                    Text(text("Лента не подключена. Целевая версия 48.3.0.",
                              "Feed unavailable. Target version 48.3.0."))
                        .foregroundColor(.secondary)
                }
            }
        }
        .navigationTitle(text("Фильтры ленты", "Feed filters"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func terms(_ title: String, _ list: Binding<String>, authorsOnly: Bool = false) -> some View {
        NavigationLink(destination: LTTerms(text: text, title: title, authors: authorsOnly, raw: list)) {
            Text(title)
            Spacer()
            Text(String(list.wrappedValue.split(separator: "\n").count)).foregroundColor(.secondary)
        }
    }

    private func threshold(_ title: String, _ value: Binding<Int>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: Binding(
                get: { value.wrappedValue == 0 ? "" : String(value.wrappedValue) },
                set: { input in
                    if input.isEmpty { value.wrappedValue = 0 }
                    else if let count = Int(input), count >= 0 { value.wrappedValue = count }
                }
            ))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .accessibilityLabel(Text(title))
        }
    }
}

private struct LTTerms: View {
    let text: LTLabels
    let title: String
    let authors: Bool
    @Binding var raw: String
    @State private var draft = ""

    private var entries: [String] { raw.split(separator: "\n").map(String.init) }
    private var candidate: String {
        var term = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if authors && term.hasPrefix("@") { term.removeFirst() }
        return term.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var valid: Bool {
        !candidate.isEmpty && !candidate.contains(where: { $0.isNewline }) &&
        !entries.contains { $0.lowercased() == candidate.lowercased() }
    }

    private func add() {
        guard valid else { return }
        raw = (entries + [candidate]).joined(separator: "\n")
        draft = ""
    }

    var body: some View {
        Form {
            Section(footer: Text(authors
                    ? text("Полное имя или @ник.", "Exact display name or @handle.")
                    : text("Любая часть подписи, без учёта регистра.",
                           "Matches any part of the caption, ignoring case."))) {
                HStack {
                    TextField(authors ? "@username" : text("Слово или фраза", "Word or phrase"),
                              text: $draft, onCommit: add)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Button(action: add) { Image(systemName: "plus.circle.fill") }
                        .buttonStyle(BorderlessButtonStyle()).disabled(!valid)
                        .accessibilityLabel(Text(text("Добавить", "Add")))
                }
            }
            ForEach(entries, id: \.self) { entry in Text(entry) }
                .onDelete { offsets in
                    var updated = entries
                    updated.remove(atOffsets: offsets)
                    raw = updated.joined(separator: "\n")
                }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
