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

    @State private var showAll = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let counts = UserDefaults.standard.dictionary(forKey: "larptok.feed.removed") as? [String: Int] ?? [:]
        let total = counts["total", default: 0]
        let ranked = reasons.sorted { counts[$0.key, default: 0] > counts[$1.key, default: 0] }
        let visible = ranked.filter { showAll || counts[$0.key, default: 0] > 0 }
        return List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text("Скрыто за всё время", "Hidden all time")).font(.subheadline).foregroundColor(.secondary)
                    Text(total.formatted()).font(.largeTitle.bold()).monospacedDigit()
                        .foregroundStyle(.tint).lineLimit(1).minimumScaleFactor(0.65)
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
                row(text("Проверено за сеанс", "Checked this session"), stats.checked)
                row(text("Скрыто за сеанс", "Hidden this session"), stats.hidden)
            }
            Section(header: LTSectionHeading(title: text("Причины скрытия", "Reasons")),
                    footer: Text(text("Один пост может совпасть с несколькими правилами. В итог он попадает один раз.",
                                      "A post may match several rules but counts once toward the total."))) {
                if visible.isEmpty {
                    Text(text("Здесь появятся причины, когда фильтры скроют первые посты.",
                              "Reasons appear once the filters hide a post."))
                        .foregroundColor(.secondary).padding(.vertical, 6)
                }
                ForEach(visible, id: \.key) { reason in
                    let count = counts[reason.key, default: 0]
                    VStack(alignment: .leading, spacing: 8) {
                        row(reason.title, count)
                        if count > 0 && total > 0 {
                            ProgressView(value: min(1, Double(count) / Double(total)))
                                .progressViewStyle(.linear).accessibilityHidden(true)
                        }
                    }.padding(.vertical, 6)
                }
                if ranked.contains(where: { counts[$0.key, default: 0] == 0 }) {
                    Button(showAll ? text("Только срабатывания", "Only matched rules")
                                   : text("Все правила", "Show all rules")) { showAll.toggle() }
                }
            }
        }
        .navigationTitle(text("Скрытые посты", "Hidden posts"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, _ count: Int) -> some View {
        let value = Text(count.formatted()).monospacedDigit().font(.body.weight(.medium))
        return Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading) { Text(title); value }
            } else {
                HStack { Text(title); Spacer(); value.fixedSize() }
            }
        }.accessibilityElement(children: .combine)
    }
}
