import SwiftUI

struct LTRemovedPosts: View {
    let text: LTLabels
    @ObservedObject private var stats = LTFeedStats.shared

    private var reasons: [(key: String, title: String)] {
        [
            ("photos", text("Фотопосты", "Photo posts")),
            ("live", text("Прямые эфиры", "Live streams")),
            ("ai", text("Контент с пометкой ИИ", "AI-generated content")),
            ("reposts", text("Чужие репосты", "Others’ reposts")),
            ("sounds", text("Звуки", "Sounds")),
            ("words", text("Слова в подписи", "Caption keywords")),
            ("authors", text("Авторы", "Authors")),
            ("countries", text("Страны", "Countries")),
            ("likes", text("Мало лайков", "Below like threshold")),
            ("views", text("Мало просмотров", "Below view threshold")),
            ("date", text("Дата публикации", "Publication date")),
            ("duration", text("Длительность", "Duration")),
            ("ads", text("Реклама", "Sponsored posts")),
            ("shopAds", text("Реклама TikTok Shop", "TikTok Shop ads")),
            ("shopVideos", text("Видео TikTok Shop", "TikTok Shop videos")),
            ("movieAds", text("Реклама фильмов", "Movie ads")),
            ("commission", text("Комиссия автора", "Commission disclosures")),
            ("recommendations", text("Рекомендации профилей", "Suggested profiles")),
            ("rewards", text("Реклама с наградами", "Reward ads")),
            ("poi", text("Реклама мест", "Location ads")),
            ("tcm", text("Реклама приложений", "App ads"))
        ]
    }

    var body: some View {
        let counts = UserDefaults.standard.dictionary(forKey: "larptok.feed.removed") as? [String: Int] ?? [:]
        List {
            Section(footer: Text(text("Счётчики хранятся на устройстве. Один пост может попасть в несколько категорий и учитывается в итоге один раз за скрытие.",
                                      "Counts stay on this device. A post may match multiple reasons but counts once per removal."))) {
                row(text("Всего скрыто", "Total hidden"), counts["total", default: 0])
                row(text("За сеанс", "This session"), stats.hidden)
            }
            Section(header: Text(text("По причинам", "By reason"))) {
                ForEach(reasons, id: \.key) { reason in
                    row(reason.title, counts[reason.key, default: 0])
                }
            }
        }
        .navigationTitle(text("Удалённые посты", "Removed posts"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, _ count: Int) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(count.formatted()).monospacedDigit().foregroundColor(.secondary)
        }
    }
}
