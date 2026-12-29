import SwiftUI

enum LTFeed {
    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Фильтры ленты", "Feed filters")
        return LTSection("feed", text("Лента", "Feed"), rows: [
            .options("ads", text("Реклама в ленте", "Feed ads"), [
                LTOption("feed.ads", text("Скрывать рекламные посты", "Hide sponsored posts"),
                         note: text("Работает отдельно от фильтров контента. Обновите ленту после изменения.",
                                    "Independent of content filters. Refresh the feed after changing this.")),
                LTOption("display.shopAds", text("Скрыть рекламу TikTok Shop", "Hide TikTok Shop ads")),
                LTOption("display.movieAds", text("Скрыть рекламу фильмов", "Hide movie ads")),
                LTOption("display.rewards", text("Скрыть рекламу с наградами", "Filter reward ads")),
                LTOption("display.poi", text("Скрыть рекламу мест", "Filter location ads")),
                LTOption("display.tcm", text("Скрыть рекламу приложений", "Hide app ads"))
            ]),
            .options("promos", text("Рекомендации и товары", "Suggestions and shopping"), [
                LTOption("display.recommendations", text("Скрыть рекомендации профилей", "Filter suggested profiles")),
                LTOption("display.shopVideos", text("Скрыть видео TikTok Shop", "Hide TikTok Shop videos")),
                LTOption("display.commission", text("Скрыть посты с пометкой о комиссии", "Hide posts with a commission disclosure"))
            ]),
            LTRow("scope", text("Где скрывать рекламу и контент", "Apply ads and content rules to")) {
                LTFilterScope(text: text)
            },
            LTRow("statistics", text("Статистика скрытых постов", "Hidden post statistics")) {
                NavigationLink(destination: LTRemovedPosts(text: text)) {
                    Text(text("Статистика скрытых постов", "Hidden post statistics"))
                }
            },
            LTRow("post", text("Текущий пост статистика ссылка звук описание", "Current post stats link sound caption")) {
                Button {
                    NotificationCenter.default.post(name: Notification.Name("LTCurrentPost"), object: nil)
                } label: {
                    Text(text("Текущий пост", "Current post"))
                }
            },
            LTRow("profile", text("Профиль автора био аватар", "Creator profile bio avatar")) {
                Button {
                    NotificationCenter.default.post(name: Notification.Name("LTProfileInfo"), object: nil)
                } label: {
                    Text(text("Информация о профиле", "Profile info"))
                }
            },
            LTRow("budget", text("Дневной лимит ленты отсрочка", "Daily feed limit snooze")) {
                Button {
                    NotificationCenter.default.post(name: Notification.Name("LTLimitSettings"), object: nil)
                } label: {
                    Text(text("Дневной лимит", "Daily limit"))
                }
            },
            LTRow("filters", title + text(" слова авторы страны лайки просмотры фото эфиры дата длительность звук реклама репосты ИИ TikTok Shop сообщения удалённые посты",
                                          " words authors countries likes views photos live date duration sound ads reposts AI TikTok Shop chats removed posts")) {
                LTFeedSettings(text: text)
            }
        ])
    }
}

private struct LTFilterScope: View {
    let text: LTLabels
    @AppStorage("larptok.feed.forYou") private var forYou = true
    @AppStorage("larptok.feed.following") private var following = true
    @AppStorage("larptok.feed.friends") private var friends = true
    @AppStorage("larptok.feed.profiles") private var profiles = false
    @AppStorage("larptok.feed.chat") private var chat = false
    @AppStorage("larptok.display.keepFriends") private var keepFriends = false

    var body: some View {
        Section(header: Text(text("Где скрывать рекламу и контент", "Apply ads and content rules to")),
                footer: Text(text("В чатах открытый вручную ролик остаётся. Исключение для личных сообщений важнее фильтра.",
                                  "The video you open in a chat stays visible. The shared post exception takes priority."))) {
            Toggle(text("Рекомендации", "For You"), isOn: $forYou)
            Toggle(text("Подписки", "Following"), isOn: $following)
            Toggle(text("Друзья", "Friends"), isOn: $friends)
            Toggle(text("Публикации в профилях", "Profile posts"), isOn: $profiles)
            Toggle(text("Лента видео в чатах", "Videos in chats"), isOn: $chat).disabled(keepFriends)
        }
    }
}

private struct LTFeedSettings: View {
    let text: LTLabels
    @AppStorage("larptok.feed.enabled") private var enabled = false
    @AppStorage("larptok.feed.following") private var following = true
    @AppStorage("larptok.feed.friends") private var friends = true
    @AppStorage("larptok.feed.photos") private var photos = false
    @AppStorage("larptok.feed.live") private var live = false
    @AppStorage("larptok.feed.ai") private var ai = false
    @AppStorage("larptok.feed.reposts") private var reposts = false
    @AppStorage("larptok.feed.sounds") private var sounds = ""
    @AppStorage("larptok.feed.minSeconds") private var minSeconds = 0
    @AppStorage("larptok.feed.maxSeconds") private var maxSeconds = 0
    @AppStorage("larptok.feed.from") private var from = 0.0
    @AppStorage("larptok.feed.until") private var until = 0.0
    @AppStorage("larptok.feed.words") private var words = ""
    @AppStorage("larptok.feed.authors") private var authors = ""
    @AppStorage("larptok.feed.likes") private var likes = 0
    @AppStorage("larptok.feed.views") private var views = 0
    @AppStorage("larptok.feed.countries") private var countries = ""
    @ObservedObject private var stats = LTFeedStats.shared

    private var additionalFilters: [LTOption] {
        [
            LTOption("display.keepFriends", text("Не фильтровать посты из личных сообщений", "Skip filters for posts shared in chats")),
            LTOption("display.soundBlock", text("Кнопка блокировки на странице звука", "Block button on sound pages"))
        ]
    }

    var body: some View {
        Form {
            Section(footer: Text(text("Правила применяются к новым загрузкам ленты.",
                                      "Rules apply to newly loaded posts."))) {
                Toggle(text("Фильтровать контент", "Filter content"), isOn: $enabled)
                NavigationLink(destination: LTRemovedPosts(text: text)) {
                    Text(text("Удалённые посты", "Removed posts"))
                }
            }
            LTFilterScope(text: text)
            Section(header: Text(text("Исключения и звук", "Exceptions and sound"))) {
                ForEach(additionalFilters) { option in LTOptionSwitch(option: option) }
            }
            Section(header: Text(text("Скрывать", "Hide"))) {
                Toggle(text("Фотопосты", "Photo posts"), isOn: $photos)
                Toggle(text("Прямые эфиры", "Live streams"), isOn: $live)
                Toggle(text("Видео с пометкой ИИ", "AI-generated videos"), isOn: $ai)
                Toggle(text("Чужие репосты в подписках и у друзей", "Others’ reposts in Following and Friends"), isOn: $reposts)
                    .disabled(!following && !friends)
                terms(text("ID звуков", "Sound IDs"), $sounds, soundIDs: true)
                terms(text("Слова в подписи", "Caption keywords"), $words)
                terms(text("Авторы", "Authors"), $authors, authorsOnly: true)
                NavigationLink(destination: LTCountries(text: text, raw: $countries)) {
                    Text(text("Страны", "Countries"))
                    Spacer()
                    Text(String(countries.split(separator: "\n").count)).foregroundColor(.secondary)
                }
            }.disabled(!enabled)
            Section(header: Text(text("Минимум", "Minimum")),
                    footer: Text(text("0 отключает порог. Посты без статистики остаются.",
                                      "Zero disables a threshold. Missing counts are ignored."))) {
                threshold(text("Лайки", "Likes"), $likes)
                threshold(text("Просмотры", "Views"), $views)
            }.disabled(!enabled)
            Section(header: Text(text("Длительность в секундах", "Duration in seconds"))) {
                threshold(text("От", "Minimum"), $minSeconds)
                threshold(text("До", "Maximum"), $maxSeconds)
                if maxSeconds > 0 && maxSeconds < minSeconds {
                    Text(text("Диапазон неверный. Фильтр выключен.", "Invalid range. Rule disabled."))
                        .foregroundColor(.red)
                }
            }.disabled(!enabled)
            Section(header: Text(text("Дата публикации", "Publication date"))) {
                dateRow(text("С", "From"), $from)
                dateRow(text("По", "Through"), $until)
                if until > 0 && from > until && !Calendar.current.isDate(
                    Date(timeIntervalSince1970: from), inSameDayAs: Date(timeIntervalSince1970: until)) {
                    Text(text("Диапазон неверный. Фильтр выключен.", "Invalid range. Rule disabled."))
                        .foregroundColor(.red)
                }
            }.disabled(!enabled)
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

    private func dateRow(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Toggle(title, isOn: Binding(get: { value.wrappedValue > 0 }, set: {
                value.wrappedValue = $0 ? Date().timeIntervalSince1970 : 0
            }))
            if value.wrappedValue > 0 {
                DatePicker(title, selection: Binding(
                    get: { Date(timeIntervalSince1970: value.wrappedValue) },
                    set: { value.wrappedValue = $0.timeIntervalSince1970 }
                ), displayedComponents: .date).labelsHidden()
            }
        }
    }

    private func terms(_ title: String, _ list: Binding<String>, authorsOnly: Bool = false,
                       soundIDs: Bool = false) -> some View {
        NavigationLink(destination: LTTerms(text: text, title: title, authors: authorsOnly,
                                           soundIDs: soundIDs, raw: list)) {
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
    let soundIDs: Bool
    @Binding var raw: String
    @State private var draft = ""

    private var entries: [String] { raw.split(separator: "\n").map(String.init) }
    private var candidate: String {
        var term = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if authors && term.hasPrefix("@") { term.removeFirst() }
        return term.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var valid: Bool {
        !candidate.isEmpty && (!soundIDs || UInt64(candidate) != nil) &&
        !candidate.contains(where: { $0.isNewline }) &&
        !entries.contains { $0.lowercased() == candidate.lowercased() }
    }

    private func add() {
        guard valid else { return }
        raw = (entries + [candidate]).joined(separator: "\n")
        draft = ""
    }

    var body: some View {
        Form {
            Section(footer: Text(soundIDs ? text("Числовой ID звука.", "Numeric sound ID.") : authors
                    ? text("Полное имя или @ник.", "Exact display name or @handle.")
                    : text("Любая часть подписи, без учёта регистра.",
                           "Matches any part of the caption, ignoring case."))) {
                HStack {
                    TextField(soundIDs ? "ID" : authors ? "@username" : text("Слово или фраза", "Word or phrase"),
                              text: $draft, onCommit: add)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Button(text("Добавить", "Add"), action: add)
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
